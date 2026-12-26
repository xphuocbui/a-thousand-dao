//! Wave 13 Sub-Lane 3B regression tests for `build_gen/**` and `rating_bg_compile/**`
//! (`RC6-03-P0-06`, `P1-37..41`, `P2-35..38`, `P3-10`, `P3-14`).

use std::num::NonZeroU32;
use std::path::PathBuf;

use serde_json::{Value, json};
use sim_combat::compiler::{compile_library, compile_sim_build_json, constants_from_game_data};
use sim_combat::ranking::{LadderData, PanelJobIn, PanelKnobs, build_ladder_data};
use sim_combat::types::{Constants, Profile};
use sim_core::{GodotPcg32, ItemId, OrdMap, PersonId};
use sim_data::{
    DataVal, FsAssetSource, GameData, ItemRecord, PersonRecord, PersonTechRecord, RatingRecord,
    ThienPhuRecord,
};
use sim_rules::dao::VariantMeta;
use sim_rules::dao::allocator_tables::{
    KS_NEVER_GREEDY_SET, PROF_ACTIVE, PROF_BOOST_SYNERGY_KS, PROF_FORBID_KEYSTONES,
    PROF_HAS_BUILD_ARTS, PROF_LIMIT_ONE_KEYSTONE,
};
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::{DaoDoGraph, NodeKind};
use sim_state::WorldDb;
use sim_world::build_gen::generator::unspent_tree_points;
use sim_world::build_gen::{
    BuildGenCache, BuildGenEnv, build_alloc_profile, clear_build_gen_cache, generate_npc_build,
    generate_npc_build_cached, natal_seasons_eff, on_stage_up, sync_natal_pause_with_gd,
    sync_natal_pause_with_graph,
};
use sim_world::rating_bg_compile::{
    PairJob, RatingBgService, RatingBudgetConfig, SeasonBatchInput, hash_batch_result,
    panel_max_fights, run_batch_with_threads_and_share, run_season_batch_with_share,
};

fn load_gd() -> Result<GameData, String> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| format!("load GameData: {e}"))
}

fn load_gd_graph() -> Result<(GameData, DaoDoGraph), String> {
    let gd = load_gd()?;
    let g = DaoDoGraph::from_game_data(&gd).map_err(|e| format!("{e:?}"))?;
    Ok((gd, g))
}

fn combat_fixture(
    gd: &GameData,
    realm: usize,
    realms_n: usize,
    spec: (i32, i32, i32),
) -> Result<(Constants, Profile, LadderData), String> {
    let (k_min, k_max, rung_div) = spec;
    let mut k = constants_from_game_data(gd).map_err(|e| format!("constants: {e:?}"))?;
    let _lib = compile_library(&mut k, gd).map_err(|e| format!("library: {e:?}"))?;
    let mut v: Value = serde_json::from_str(concat!(
        r#"{"name":"F","realm":0,"M":3.0,"layers":null,"n_body":1.0,"n_qi":1.0,"crit":0.05,"#,
        r#""crit_mult":1.7,"evade":0.05,"acc":0.0,"ward_pts":0.0,"ward_layer":1.0,"#,
        r#""ward_bill_pct":0.0,"drain":0.0,"block":0.0,"body_pts":0.0,"body_block":0.0,"#,
        r#""bs_mult":1.0,"regen_bonus":0.0,"hregen":0.0,"healing":0.0,"cost_red":0.0,"#,
        r#""hp_pay":0.0,"gain_on_hit":0.0,"leech_qi":0.0,"leech_hp":0.0,"reserved":0.0,"#,
        r#""stage_mult":1.0,"art_speed_pct":0.0,"basic_speed_pct":0.0,"opening_haste_pct":0.0,"#,
        r#""effects":[],"arts":[{"id":"strike","c":1.2,"cd":2.0,"dtype":"phys","role":"","cost":null}]}"#,
    ))
    .map_err(|e| format!("build json: {e}"))?;
    v["realm"] = json!(realm);
    v["M"] = json!(3.0 + realm as f64);
    let prof = compile_sim_build_json(&k, &v).map_err(|e| format!("profile: {e:?}"))?;
    let ladders: Vec<Vec<f64>> = (0..realms_n)
        .map(|r| {
            (k_min..=k_max)
                .map(|rk| 1000.0 + r as f64 * 10_000.0 + rk as f64 * 15.0)
                .collect()
        })
        .collect();
    let ladder = build_ladder_data(&vec![&prof; realms_n], ladders, k_min, k_max, rung_div)
        .map_err(|e| format!("ladder: {e:?}"))?;
    Ok((k, prof, ladder))
}

fn upsert_npc(db: &mut WorldDb, id: u32, realm: i64, level: i64) -> PersonId {
    assert!(id > 0);
    let pid = PersonId::new(NonZeroU32::new(id).unwrap_or(NonZeroU32::MIN));
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            alive: true,
            realm_index: realm,
            level,
            level_peak: level,
            thien_phu: Some(ThienPhuRecord::default()),
            ..PersonRecord::default()
        },
    );
    pid
}

fn upsert_art(db: &mut WorldDb, id: u32, owner: PersonId) -> ItemId {
    assert!(id > 0);
    let iid = ItemId::new(NonZeroU32::new(id).unwrap_or(NonZeroU32::MIN));
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            kind: Some("artifact".to_owned()),
            owner_id: Some(owner.to_string()),
            ..ItemRecord::default()
        },
    );
    iid
}

fn seed_rating(db: &mut WorldDb, pid: PersonId, base: f64, off: f64, n: i64, panels: i64) {
    let id = pid.to_string();
    db.ratings.insert(
        id.clone(),
        RatingRecord {
            id,
            base: Some(base),
            offset: Some(off),
            n: Some(n),
            realm: Some(1),
            state: Some("rated".to_owned()),
            panels: Some(panels),
            sig: Some("old_sig".to_owned()),
            ..RatingRecord::default()
        },
    );
}

fn panel_job(prof: &Profile, id: &str, realm: usize, warm: bool, coarse: bool) -> PanelJobIn {
    PanelJobIn {
        profile: prof.clone(),
        id: id.to_owned(),
        realm,
        warm,
        start_k: 0,
        coarse,
        counts: Vec::new(),
    }
}

fn fast_knobs() -> PanelKnobs {
    PanelKnobs {
        warm_step: 8,
        cold_step: 16,
        probe_fights: 2,
        coarse_probe_fights: 1,
        coarse_bracket: 8,
        prior_games: 1.0,
    }
}

fn make_batch(
    season: i64,
    combat: (Constants, LadderData, Vec<Profile>),
    jobs: (Vec<PairJob>, Vec<PanelJobIn>),
    knobs: PanelKnobs,
    budget: usize,
) -> SeasonBatchInput {
    SeasonBatchInput {
        season,
        game_seed: 19,
        constants: combat.0,
        ladder: combat.1,
        profiles: combat.2,
        pair_jobs: jobs.0,
        panel_jobs: jobs.1,
        knobs,
        budget: RatingBudgetConfig {
            live_budget: budget,
            stress_budget: budget,
        },
        stress_mode: false,
    }
}

fn find_cluster(m_idx: &MasteryIndex, group: &str) -> Result<u32, String> {
    m_idx
        .non_keystone_clusters
        .iter()
        .copied()
        .find(|&cid| m_idx.cluster_group(cid) == Some(group))
        .ok_or_else(|| format!("missing cluster {group}"))
}

fn set_natal(db: &mut WorldDb, pid: PersonId, eq: Vec<String>, base_s: i64, anchor: i64) {
    if let Some(p) = db.people.get_mut(pid) {
        p.natal_item_id = eq.first().cloned();
        p.equipped = Some(json!(eq));
        p.natal_base_seasons = Some(base_s);
        p.natal_anchor_season = Some(anchor);
        p.natal_paused = Some(false);
    }
}

fn find_damaging_tech_id(gd: &GameData) -> Result<String, String> {
    for (_, k, tpl) in gd.items_cong_phap.templates.iter() {
        let ok = tpl.abilities.iter().any(|ab| {
            ab.get("unlock_layer")
                .and_then(DataVal::as_i64)
                .unwrap_or(1)
                <= 1
                && ab
                    .get("ability_id")
                    .and_then(DataVal::as_str)
                    .and_then(|aid| gd.combat_arts.get_by_key(aid))
                    .is_some_and(|a| {
                        a.fields
                            .get("c_art")
                            .and_then(DataVal::as_f64)
                            .unwrap_or(0.0)
                            > 0.0
                            && (!a.element.is_empty() || !a.tags.is_empty() || a.kind == "phys")
                    })
        });
        if ok {
            return Ok(k.to_owned());
        }
    }
    Err("expected damaging cong_phap template in live GameData".to_owned())
}

fn setup_tech_npc(
    db: &mut WorldDb,
    id: u32,
    realm: i64,
    lv: i64,
    tech: &str,
    start: u32,
) -> PersonId {
    let pid = upsert_npc(db, id, realm, lv);
    let mut techs = OrdMap::new();
    techs.insert(
        tech.to_owned(),
        PersonTechRecord {
            id: Some(tech.to_owned()),
            layer: Some(3),
            ..PersonTechRecord::default()
        },
    );
    if let Some(p) = db.people.get_mut(pid) {
        p.main_tech = Some(tech.to_owned());
        p.techniques = techs;
        p.tree_nodes = vec![start];
        p.linh_can = Some(json!({"elements": {"hoa": 80.0}, "variants": {}, "road": {}}));
    }
    pid
}

#[test]
fn p0_06_build_gen_alloc_profile_and_keystone_boost() -> Result<(), String> {
    let (gd, graph) = load_gd_graph()?;
    let tech_id = find_damaging_tech_id(&gd)?;
    let start_id = *graph.starts.get("hoa").expect("hoa start");
    let ks_id = graph
        .nodes
        .iter()
        .find(|n| n.kind == NodeKind::Keystone)
        .expect("ks")
        .raw_id;
    let mut db = WorldDb::new();

    // (a) Core Formation (realm=2) non-authored NPC with 1 tech and 0 initial keystones.
    let p_cf = setup_tech_npc(&mut db, 101, 2, 41, &tech_id, start_id);
    let prof_cf = build_alloc_profile(&db, db.people.get(p_cf).expect("cf"), &graph, &gd, false);
    let want = PROF_ACTIVE | PROF_LIMIT_ONE_KEYSTONE | PROF_BOOST_SYNERGY_KS | PROF_HAS_BUILD_ARTS;
    assert_eq!(prof_cf.flags & want, want);
    assert!(prof_cf.active_tags != 0 && prof_cf.dmg_tags != 0 && !prof_cf.art_entries.is_empty());

    // Initial keystone present -> PROF_BOOST_SYNERGY_KS clears.
    db.people.get_mut(p_cf).expect("cf").tree_nodes.push(ks_id);
    let prof_ks = build_alloc_profile(&db, db.people.get(p_cf).expect("cf"), &graph, &gd, false);
    assert_eq!(prof_ks.flags & PROF_BOOST_SYNERGY_KS, 0);

    // (b) Authored cast NPC gets PROF_FORBID_KEYSTONES and allocates 0 keystones.
    let p_cast = setup_tech_npc(&mut db, 102, 1, 20, &tech_id, start_id);
    db.people.get_mut(p_cast).expect("cast").cast_key = Some("authored_cast_test".to_owned());
    let prof_cast =
        build_alloc_profile(&db, db.people.get(p_cast).expect("cast"), &graph, &gd, true);
    assert_ne!(prof_cast.flags & PROF_FORBID_KEYSTONES, 0);
    let mut rng_cast = GodotPcg32::keyed_str("p0_06_cast");
    let built_cast =
        generate_npc_build(&db, p_cast, &graph, &gd, 40, 2_000, &mut rng_cast).expect("cast");
    assert!(
        built_cast
            .plan
            .opened
            .iter()
            .all(|&n| graph.node(n).is_none_or(|x| x.kind != NodeKind::Keystone))
    );

    // (c) Foundation (realm=1) non-authored NPC gets PROF_HAS_BUILD_ARTS, no boost, 0 KS_NEVER_GREEDY.
    let p_fnd = setup_tech_npc(&mut db, 103, 1, 20, &tech_id, start_id);
    let prof_fnd = build_alloc_profile(&db, db.people.get(p_fnd).expect("fnd"), &graph, &gd, false);
    assert_ne!(prof_fnd.flags & PROF_HAS_BUILD_ARTS, 0);
    assert_eq!(prof_fnd.flags & PROF_BOOST_SYNERGY_KS, 0);
    let mut rng_fnd = GodotPcg32::keyed_str("p0_06_fnd");
    let built_fnd =
        generate_npc_build(&db, p_fnd, &graph, &gd, 50, 2_000, &mut rng_fnd).expect("fnd");
    for &nid in &built_fnd.plan.opened {
        if let Some(nd) = graph.node(nid)
            && nd.kind == NodeKind::Keystone
            && let Some(eff) = nd.effect.as_deref()
        {
            let short = eff.split(" (").next().unwrap_or(eff).trim();
            assert!(!KS_NEVER_GREEDY_SET.contains(&short), "forbidden: {short}");
        }
    }
    clear_build_gen_cache();
    Ok(())
}

#[test]
fn p1_37_build_gen_seeds_empty_tree_nodes_via_npc_start() -> Result<(), String> {
    let (gd, graph) = load_gd_graph()?;
    let meta = VariantMeta::from_game_data(&gd);
    let mut db = WorldDb::new();
    let pid = upsert_npc(&mut db, 201, 0, 5);
    let p = db.people.get_mut(pid).expect("p");
    p.tree_points = Some(5);
    p.linh_can = Some(json!({"elements": {"moc": 60.0}, "variants": {}, "road": {}}));
    let root = sim_world::build_gen::extract_root_state(db.people.get(pid).expect("p"));
    let expected_start = graph.npc_start(&root, &meta).expect("moc start");
    let plan = on_stage_up(&mut db, pid, &graph, &gd, 77, 4810).expect("stage_up");
    assert!(!plan.opened.is_empty());
    let after = db.people.get(pid).expect("after");
    assert_eq!(after.tree_nodes.first().copied(), Some(expected_start));
    assert!(
        after
            .tree_nodes
            .iter()
            .any(|nid| !graph.start_of.contains_key(nid))
    );
    assert!(after.tree_points.expect("remaining") < 5);
    clear_build_gen_cache();
    Ok(())
}

#[test]
fn p1_38_sync_natal_pause_dao_mods_slot_check_and_cap3() -> Result<(), String> {
    let (gd, graph) = load_gd_graph()?;
    let m_idx = MasteryIndex::build(&graph, &gd.dao_do_masteries);
    let metal_cid = find_cluster(&m_idx, "metal_blade")?;
    let metal_notable = m_idx.cluster_notables.get(&metal_cid).expect("metal")[0];

    let mut db = WorldDb::new();
    let pid = upsert_npc(&mut db, 301, 2, 41);
    let eq_ids: Vec<String> = (0..6u32)
        .map(|i| upsert_art(&mut db, 901 + i, pid).to_string())
        .collect();
    // Realm 2 extra=4 + cap(3)=1 => limit=5 (than_hon=0). 6 extras overflow #6 while natal stays #1.
    db.people.get_mut(pid).expect("p").capabilities = Some(json!([3]));
    set_natal(&mut db, pid, eq_ids, 10, 100);

    // 1. Natal fits in Extra slot #1 despite 6th artifact overflowing => stays unpaused.
    assert!(!sync_natal_pause_with_graph(
        &mut db,
        Some(&gd),
        Some(&graph),
        pid,
        110
    ));
    assert_eq!(db.people.get(pid).expect("p").natal_paused, Some(false));
    // 2. artifact_slots = -5 (limit=0) => pauses & banks at 2x speed under cap(3).
    db.people.get_mut(pid).expect("p").interaction_buffs =
        Some(json!([{"stat": "artifact_slots", "value": -5.0}]));
    assert!(sync_natal_pause_with_graph(
        &mut db,
        Some(&gd),
        Some(&graph),
        pid,
        120
    ));
    let paused = db.people.get(pid).expect("paused");
    assert_eq!(paused.natal_paused, Some(true));
    assert_eq!(paused.natal_anchor_season, Some(-1));
    assert_eq!(paused.natal_base_seasons, Some(10 + (120 - 100) * 2));
    // 3. Grant Cluster Mastery `metal_extra_slot` (+1 artifact_slots => limit=1) => unpauses!
    let pm = db.people.get_mut(pid).expect("p");
    pm.tree_nodes = vec![metal_notable];
    pm.dao_do_masteries = Some(json!({ metal_cid.to_string(): "metal_extra_slot" }));
    assert!(sync_natal_pause_with_graph(
        &mut db,
        Some(&gd),
        Some(&graph),
        pid,
        125
    ));
    let resumed = db.people.get(pid).expect("resumed");
    assert_eq!(resumed.natal_paused, Some(false));
    assert_eq!(resumed.natal_anchor_season, Some(125));
    assert_eq!(natal_seasons_eff(resumed, 130), 50 + (130 - 125) * 2);
    clear_build_gen_cache();
    Ok(())
}

#[test]
fn p1_39_way_points_spent_uses_dao_node_cost_2() -> Result<(), String> {
    let (gd, graph) = load_gd_graph()?;
    assert_eq!(sim_rules::dao::way::node_cost(&gd), 2);
    let p = PersonRecord {
        id: "p39".to_owned(),
        alive: true,
        realm_index: 2,
        level: 41,
        level_peak: 41,
        way_nodes_open: Some(json!({"am": [0, 1, 2, 3]})),
        ..PersonRecord::default()
    };
    let expected = (sim_rules::cultivation::ladder::points_total(&gd, 41) - 3 * 2).max(0);
    assert_eq!(unspent_tree_points(&graph, &gd, &p), expected);
    Ok(())
}

#[test]
fn p1_40_roll_ratings_enforces_realm_panels_before_and_snapshot_sig() -> Result<(), String> {
    let gd = load_gd()?;
    let (k, prof, ladder) = combat_fixture(&gd, 1, 3, (-16, 16, 8))?;
    let mut db = WorldDb::new();
    let [p1, p2, p3] = [1, 2, 3].map(|id| {
        let pid = upsert_npc(&mut db, id, 1, 20);
        seed_rating(&mut db, pid, 21_000.0, 0.0, 0, 1);
        pid
    });
    let sig_t0 = sim_world::rating_bg_compile::build_rating_sig_at_season(
        db.people.get(p2).expect("p2"),
        Some(&db),
        Some(4801),
    );
    let jobs = [p1, p2, p3]
        .iter()
        .map(|pid| panel_job(&prof, &pid.to_string(), 1, true, false))
        .collect();
    let batch = make_batch(
        4801,
        (k, ladder, vec![prof; 3]),
        (Vec::new(), jobs),
        fast_knobs(),
        2_400,
    );
    let mut svc = RatingBgService::new(true, RatingBudgetConfig::default());
    svc.start_ratings_batch_with_db(&db, &batch);

    // Mutate AFTER T-1 snapshot and BEFORE T commit:
    db.people.get_mut(p1).expect("p1").realm_index = 2;
    let sword = upsert_art(&mut db, 701, p2);
    db.items.get_mut(sword).expect("s").attack = Some(99.0);
    db.people.get_mut(p2).expect("p2").equipped = Some(json!([sword.to_string()]));
    let sig_t1 = sim_world::rating_bg_compile::build_rating_sig_at_season(
        db.people.get(p2).expect("p2"),
        Some(&db),
        Some(4801),
    );
    assert_ne!(sig_t0, sig_t1);
    db.ratings.get_mut("p3").expect("r3").panels = Some(2);

    assert_eq!(svc.roll_ratings_into_db(&mut db, &[p1, p2, p3]), Some(4801));
    assert_eq!(db.ratings.get("p1").expect("r1").base, Some(21_000.0));
    assert_eq!(db.ratings.get("p1").expect("r1").panels, Some(1));
    let r2 = db.ratings.get("p2").expect("r2");
    assert_eq!(r2.panels, Some(2));
    assert_eq!(r2.sig.as_deref(), Some(sig_t0.as_str()));
    assert_ne!(r2.sig.as_deref(), Some(sig_t1.as_str()));
    assert_eq!(db.ratings.get("p3").expect("r3").base, Some(21_000.0));
    assert_eq!(db.ratings.get("p3").expect("r3").panels, Some(2));
    Ok(())
}

#[test]
fn p1_41_season_batch_panel_budget_no_overshoot_and_coarse_fit() -> Result<(), String> {
    let gd = load_gd()?;
    let (k, prof, ladder) = combat_fixture(&gd, 0, 1, (-256, 416, 32))?;
    let knobs = PanelKnobs {
        warm_step: 16,
        cold_step: 64,
        probe_fights: 8,
        coarse_probe_fights: 4,
        coarse_bracket: 32,
        prior_games: 1.0,
    };
    assert!(panel_max_fights(-256, 416, 0, false, false, &knobs) > 90);
    assert!(panel_max_fights(-256, 416, 0, false, true, &knobs) <= 90);

    // live_budget=180, share=0.5 => panel_budget=90. Full p1 skipped; coarse p2/p3 fit <= 90.
    let jobs = vec![
        panel_job(&prof, "p1", 0, false, false),
        panel_job(&prof, "p2", 0, false, true),
        panel_job(&prof, "p3", 0, false, true),
    ];
    let batch = make_batch(
        4950,
        (k, ladder, vec![prof]),
        (Vec::new(), jobs),
        knobs,
        180,
    );
    let res = run_season_batch_with_share(&batch, 0.5);
    assert!(res.panel_outputs.iter().map(|o| o.fights).sum::<i32>() <= 90);
    assert!(!res.panel_outputs.is_empty() && res.panel_coarse.iter().all(|&c| c));
    assert!(!res.panel_ids.iter().any(|id| id == "p1"));
    Ok(())
}

#[test]
fn p2_35_build_gen_empty_insect_colonies_and_peak_realm() -> Result<(), String> {
    let (gd, graph) = load_gd_graph()?;
    let m_idx = MasteryIndex::build(&graph, &gd.dao_do_masteries);
    let comp_cid = find_cluster(&m_idx, "companion")?;
    let fire_cid = find_cluster(&m_idx, "fire_offense")?;
    let mut db = WorldDb::new();
    let pid = upsert_npc(&mut db, 401, 1, 20);
    let p = db.people.get_mut(pid).expect("p");
    p.level_peak = 45;
    p.tree_nodes = vec![
        m_idx.cluster_notables.get(&comp_cid).expect("comp")[0],
        m_idx.cluster_notables.get(&fire_cid).expect("fire")[0],
    ];
    p.insect_colonies = Some(json!([]));
    p.linh_can = Some(json!({"elements": {"tho": 50.0}, "variants": {}, "road": {}}));

    let cache = BuildGenCache::build(&gd, &graph);
    let env = BuildGenEnv {
        graph: &graph,
        gd: &gd,
        cache: &cache,
    };
    let mut rng = GodotPcg32::keyed_str("p2_35_empty");
    let empty = generate_npc_build_cached(&db, pid, env, 0, 100, &mut rng).expect("empty");
    assert_eq!(empty.picked_masteries.len(), 1);
    assert!(empty.picked_masteries.contains_key(&fire_cid));

    db.people.get_mut(pid).expect("p").insect_colonies = Some(json!([{"species": "fire_ant"}]));
    let mut rng2 = GodotPcg32::keyed_str("p2_35_nonempty");
    let comp = generate_npc_build_cached(&db, pid, env, 0, 100, &mut rng2).expect("comp");
    assert!(comp.picked_masteries.contains_key(&comp_cid));
    clear_build_gen_cache();
    Ok(())
}

#[test]
fn p2_36_cache_key_hashes_caps_bases_and_dedups_tree_nodes() -> Result<(), String> {
    let (gd, graph) = load_gd_graph()?;
    let mut ns = graph
        .nodes
        .iter()
        .filter(|n| !graph.start_of.contains_key(&n.raw_id))
        .map(|n| n.raw_id);
    let (n1, n2) = (ns.next().expect("n1"), ns.next().expect("n2"));
    let p_dup = PersonRecord {
        id: "p36".to_owned(),
        alive: true,
        realm_index: 2,
        level: 41,
        level_peak: 41,
        tree_nodes: vec![n1, n1, n2, n2],
        ..PersonRecord::default()
    };
    let expected = (sim_rules::cultivation::ladder::points_total(&gd, 41) - 2).max(0);
    assert_eq!(unspent_tree_points(&graph, &gd, &p_dup), expected);

    // Mutate artifact base ("phi_kiem") roles without changing bases.len() => cache MUST bust.
    clear_build_gen_cache();
    let mut gd_ok = gd.clone();
    gd_ok.items_artifacts.equip.insert(
        "extra_slots_by_realm".to_owned(),
        DataVal::List(vec![DataVal::Int(0); 5]),
    );
    let mut gd_mut = gd_ok.clone();
    for b in &mut gd_mut.items_artifacts.bases {
        if b.get("id").and_then(DataVal::as_str) == Some("phi_kiem")
            && let DataVal::Map(ref mut m) = *b
        {
            m.insert("roles".to_owned(), DataVal::List(Vec::new()));
        }
    }
    let mut db = WorldDb::new();
    let pid = upsert_npc(&mut db, 411, 2, 41);
    let iid = upsert_art(&mut db, 412, pid);
    db.items.get_mut(iid).expect("iid").base = Some("phi_kiem".to_owned());
    set_natal(&mut db, pid, vec![iid.to_string()], 0, 100);
    assert!(!sync_natal_pause_with_gd(&mut db, Some(&gd_ok), pid, 105));
    assert!(sync_natal_pause_with_gd(&mut db, Some(&gd_mut), pid, 105));
    assert_eq!(db.people.get(pid).expect("p").natal_paused, Some(true));

    // Mutate capability(3) params["slots"] (1 -> 0) without changing len/keys => cache MUST bust.
    let p2 = db.people.get_mut(pid).expect("p");
    p2.capabilities = Some(json!([3]));
    p2.natal_paused = Some(false);
    p2.natal_anchor_season = Some(105);
    db.items.get_mut(iid).expect("iid").base = None;
    let mut gd_cap0 = gd_ok.clone();
    let mut cap3 = gd_cap0
        .dao_do_capabilities
        .get_by_key("3")
        .expect("cap3")
        .clone();
    cap3.params.insert("slots".to_owned(), DataVal::Int(0));
    gd_cap0.dao_do_capabilities.intern("3".to_owned(), cap3);
    assert!(!sync_natal_pause_with_gd(&mut db, Some(&gd_ok), pid, 110));
    assert!(sync_natal_pause_with_gd(&mut db, Some(&gd_cap0), pid, 110));
    assert_eq!(db.people.get(pid).expect("p").natal_paused, Some(true));
    clear_build_gen_cache();
    Ok(())
}

#[test]
fn p2_37_prev_dirty_reset_and_elo_knobs_from_gd() -> Result<(), String> {
    let mut gd = load_gd()?;
    for (k, v) in [
        ("K_0", 60.0),
        ("K_min", 20.0),
        ("n_half", 5.0),
        ("offset_cap", 150.0),
        ("offset_keep", 0.25),
    ] {
        gd.combat_rankings
            .config
            .insert(k.to_owned(), DataVal::Float(v));
    }
    let mut svc = RatingBgService::new(true, RatingBudgetConfig::default());
    svc.configure_from_gd(&gd);
    assert_eq!(svc.elo_knobs(), (60.0, 20.0, 5.0, 150.0, 0.25));

    let mut db = WorldDb::new();
    let [p1, p2] = [1, 2].map(|id| {
        let pid = upsert_npc(&mut db, id, 1, 20);
        seed_rating(&mut db, pid, 1200.0, 40.0, 10, 0);
        pid
    });
    let (k, prof, ladder) = combat_fixture(&gd, 1, 2, (-8, 8, 8))?;
    let batch_for = |s: i64, pid: PersonId| {
        let pj = vec![panel_job(&prof, &pid.to_string(), 1, true, false)];
        make_batch(
            s,
            (k.clone(), ladder.clone(), vec![prof.clone()]),
            (Vec::new(), pj),
            fast_knobs(),
            2_400,
        )
    };

    svc.start_ratings_batch_with_db(&db, &batch_for(4801, p1));
    assert_eq!(svc.roll_ratings_into_db(&mut db, &[p1]), Some(4801));
    let r1_s1 = db.ratings.get("p1").expect("r1 s1").clone();
    assert_eq!(r1_s1.offset, Some(10.0));
    assert_eq!(r1_s1.prev, Some(1240.0));
    let p1_new = r1_s1.base.expect("base") + r1_s1.offset.expect("off");
    svc.start_ratings_batch_with_db(&db, &batch_for(4802, p2));
    assert_eq!(svc.roll_ratings_into_db(&mut db, &[p2]), Some(4802));
    assert!((db.ratings.get("p1").expect("r1 s2").prev.expect("prev") - p1_new).abs() < 0.11);
    Ok(())
}

#[test]
fn p3_10_panel_budget_share_zero_threads_and_coarse_hash() -> Result<(), String> {
    let mut gd = load_gd()?;
    gd.combat_rankings
        .config
        .insert("panel_budget_share".to_owned(), DataVal::Float(0.0));
    let mut svc = RatingBgService::new(true, RatingBudgetConfig::default());
    svc.configure_from_gd(&gd);
    assert_eq!(svc.panel_budget_share(), 0.0);

    let (k, prof, ladder) = combat_fixture(&gd, 0, 1, (-16, 16, 8))?;
    let pair = PairJob {
        lo_id: "p1".into(),
        hi_id: "p2".into(),
        a_idx: 0,
        b_idx: 1,
        duel_idx: 0,
        as_a: true,
    };
    let pjob = panel_job(&prof, "p1", 0, true, true);
    let batch = make_batch(
        4999,
        (k, ladder, vec![prof.clone(), prof]),
        (vec![pair], vec![pjob]),
        fast_knobs(),
        2_400,
    );

    let r1 = run_batch_with_threads_and_share(&batch, 1, 0.0);
    let r2 = run_batch_with_threads_and_share(&batch, 2, 0.0);
    assert!(
        r1.panel_outputs.is_empty() && r1.pair_scores.len() == 1 && r1.digest_hex == r2.digest_hex
    );

    let mut db = WorldDb::new();
    let p1 = upsert_npc(&mut db, 1, 0, 1);
    let _p2 = upsert_npc(&mut db, 2, 0, 1);
    svc.start_ratings_batch_with_db(&db, &batch);
    assert_eq!(svc.roll_ratings_into_db(&mut db, &[p1]), Some(4999));
    assert!(db.ratings.get("p1").is_none());
    let mut r_full = run_season_batch_with_share(&batch, 0.5);
    assert_eq!(r_full.panel_coarse, vec![true]);
    let h_coarse = hash_batch_result(&r_full);
    r_full.panel_coarse[0] = false;
    assert_ne!(h_coarse, hash_batch_result(&r_full));
    Ok(())
}
