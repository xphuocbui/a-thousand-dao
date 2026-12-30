//! Regression tests for `T-033` (`DaoMasterySlotDto.unlocked` + authoritative respec costs),
//! `T-035` (`SimHost` lazy `DaoDoTopologyView` cache & invalidation on reload), and `T-021`
//! (live fight playback SFX cues strictly validated against `AudioCue::VALID_SFX_CUES`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{AudioCue, DaoDoView, DaoMasterySlotDto, Reply, ViewReq, WireRequest};
use sim_core::{IdKey, PersonId};
use sim_data::{FsAssetSource, GameData, PersonRecord};
use sim_rules::dao::mastery::reallocate_cost_lt as mastery_reallocate_cost_lt;
use sim_rules::dao::tree::respec_unit_cost_lt;
use sim_rules::dao::way::{respec_cost_lt as way_respec_cost_lt, way_respec_mult};
use sim_session::SimHost;
use sim_session::views::dao::build_dao_do_state_cached;
use sim_session::views::fight::fight_compile::CompileGraphs;
use sim_session::views::fight::run_live_practice_fight_with_graphs;
use sim_state::{SessionState, WorldDb};

fn shared_gd() -> Result<&'static GameData, String> {
    static GD: OnceLock<Result<GameData, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| format!("load GameData: {e}"))
    })
    .as_ref()
    .map_err(Clone::clone)
}

fn data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data")
}

fn make_player_host(gd: &GameData, realm_index: i64, tree_points: i64) -> Result<SimHost, String> {
    let mut host = SimHost::new(42);
    host.attach_game_data(Arc::new(gd.clone()));
    let pid = PersonId::from_raw(1).ok_or_else(|| "nonzero player id".to_owned())?;
    let player = PersonRecord {
        id: pid.to_string(),
        name: "Test Cultivator".to_owned(),
        alive: true,
        is_player: true,
        age: 30.0,
        realm_index,
        level: realm_index * 10 + 1,
        level_peak: realm_index * 10 + 1,
        tree_points: Some(tree_points),
        vitality: 1.0,
        linh_can: Some(json!({ "elements": { "hoa": 80.0 } })),
        ..PersonRecord::default()
    };
    let mut db = WorldDb::default();
    db.upsert_person(pid, player);
    db.ledger.set_player_id_raw(Some(pid));
    host.install_world_state(1, 0, 42, 42, db, false);
    Ok(host)
}

fn query_dao_do_state(host: &mut SimHost) -> Result<DaoDoView, String> {
    let req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::DaoDoState { person_id: None },
        locale: None,
    })
    .map_err(|e| e.to_string())?;
    let raw = host.post(&req);
    match serde_json::from_slice::<Reply>(&raw).map_err(|e| e.to_string())? {
        Reply::DaoDoState(view) => Ok(view),
        other => Err(format!("expected Reply::DaoDoState, got {other:?}")),
    }
}

#[test]
fn t033_dao_mastery_slot_unlocked_distinguishes_small_vs_notable() -> Result<(), String> {
    let gd = shared_gd()?;
    let mut host = make_player_host(gd, 2, 20)?;
    let graph = host
        .graph_cache()
        .dao_graph()
        .ok_or_else(|| "expected DaoDoGraph".to_owned())?;
    let mi = host
        .graph_cache()
        .mastery_index()
        .ok_or_else(|| "expected MasteryIndex".to_owned())?;

    // Find a valid mastery cluster that has both a non-notable node and a notable node.
    let (&cid, notables) = mi
        .cluster_notables
        .iter()
        .find(|(cid, nlist)| {
            !nlist.is_empty()
                && gd
                    .dao_do_map
                    .nodes
                    .iter()
                    .any(|nd| nd.cluster == Some(**cid) && nd.kind == "small")
        })
        .ok_or_else(|| "expected mastery cluster with small + notable nodes".to_owned())?;
    let small_id = gd
        .dao_do_map
        .nodes
        .iter()
        .find(|nd| nd.cluster == Some(cid) && nd.kind == "small")
        .map(|nd| nd.id)
        .ok_or_else(|| "expected small node".to_owned())?;
    let notable_id = notables[0];
    let _ = graph;

    let pid = PersonId::from_raw(1).ok_or_else(|| "nonzero player id".to_owned())?;
    // Only small node allocated -> slot appears with open_nodes_in_cluster == 1, unlocked == false.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.tree_nodes = vec![small_id];
    }
    let state_small = query_dao_do_state(&mut host)?;
    let slot_small = state_small
        .masteries
        .iter()
        .find(|m| m.cluster_id == cid)
        .ok_or_else(|| format!("expected mastery slot for cluster {cid}"))?;
    assert_eq!(slot_small.open_nodes_in_cluster, 1);
    assert!(
        !slot_small.unlocked,
        "small node alone must not unlock cluster {cid} mastery"
    );

    // Serialize check: `"unlocked": false` is emitted on the wire, and missing field defaults false.
    let slot_json = serde_json::to_value(slot_small).map_err(|e| e.to_string())?;
    assert_eq!(
        slot_json.get("unlocked").and_then(|v| v.as_bool()),
        Some(false)
    );
    let compat: DaoMasterySlotDto = serde_json::from_value(json!({
        "cluster_id": cid,
        "group_id": slot_small.group_id,
        "active_mastery_id": null,
        "open_nodes_in_cluster": 1
    }))
    .map_err(|e| e.to_string())?;
    assert!(!compat.unlocked);

    // Notable node also allocated -> unlocked == true.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.tree_nodes = vec![small_id, notable_id];
    }
    let state_notable = query_dao_do_state(&mut host)?;
    let slot_notable = state_notable
        .masteries
        .iter()
        .find(|m| m.cluster_id == cid)
        .ok_or_else(|| format!("expected mastery slot for cluster {cid}"))?;
    assert_eq!(slot_notable.open_nodes_in_cluster, 2);
    assert!(
        slot_notable.unlocked,
        "notable node must unlock cluster {cid} mastery"
    );
    Ok(())
}

#[test]
fn t033_dao_do_view_emits_authoritative_respec_costs_for_all_realms() -> Result<(), String> {
    let gd = shared_gd()?;
    let expected_unit = [20_u32, 120, 800, 5_000, 30_000];
    let expected_mastery = [0_u32, 500, 2_000, 10_000, 40_000];
    assert_eq!(way_respec_mult(gd), 2);

    for realm in 0_u32..=4 {
        let mut host = make_player_host(gd, i64::from(realm), 100)?;
        let view = query_dao_do_state(&mut host)?;
        assert_eq!(view.realm_index, Some(realm as i32));
        let unit = respec_unit_cost_lt(realm, Some(gd)) as u32;
        assert_eq!(unit, expected_unit[realm as usize]);
        assert_eq!(view.respec_unit_cost_lt, Some(unit));
        assert_eq!(view.side_tree_respec_cost_lt, Some(unit));
        assert_eq!(view.way_respec_mult, Some(2));
        assert_eq!(
            view.way_respec_cost_lt,
            Some(way_respec_cost_lt(realm, gd) as u32)
        );
        assert_eq!(view.way_respec_cost_lt, Some(unit * 2));
        let mastery_fee = mastery_reallocate_cost_lt(realm, gd) as u32;
        assert_eq!(mastery_fee, expected_mastery[realm as usize]);
        assert_eq!(view.mastery_reallocate_cost_lt, Some(mastery_fee));
    }

    // Fallback when GameData is absent still uses realm_index, never total points.
    let pid = PersonId::from_raw(1).ok_or_else(|| "nonzero player id".to_owned())?;
    let mut db = WorldDb::default();
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            alive: true,
            is_player: true,
            realm_index: 0,
            tree_points: Some(100),
            ..PersonRecord::default()
        },
    );
    let session = SessionState {
        player_id: pid.to_string(),
        ..SessionState::default()
    };
    let view_no_gd = build_dao_do_state_cached(None, &session, &db, None, None, None, None)
        .ok_or_else(|| "expected DaoDoView without GameData".to_owned())?;
    assert_eq!(view_no_gd.respec_unit_cost_lt, Some(20));
    assert_eq!(view_no_gd.side_tree_respec_cost_lt, Some(20));
    assert_eq!(view_no_gd.way_respec_mult, Some(2));
    assert_eq!(view_no_gd.way_respec_cost_lt, Some(40));
    assert_eq!(view_no_gd.mastery_reallocate_cost_lt, Some(0));
    Ok(())
}

#[test]
fn t035_sim_host_caches_dao_do_topology_and_invalidates_on_reload() -> Result<(), String> {
    let mut empty_host = SimHost::new(7);
    assert!(empty_host.graph_cache().dao_topology().is_none());
    let req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::DaoDoTopology,
        locale: None,
    })
    .map_err(|e| e.to_string())?;
    let err_raw = empty_host.post(&req);
    match serde_json::from_slice::<Reply>(&err_raw).map_err(|e| e.to_string())? {
        Reply::Error { error } => assert_eq!(error.code, "game_data_not_loaded"),
        other => return Err(format!("expected game_data_not_loaded, got {other:?}")),
    }

    let mut host = SimHost::new(7);
    host.load_game_data_dir(&data_dir())?;
    assert!(
        !host.graph_cache().dao_topology_loaded(),
        "DaoDoTopologyView must stay lazy until first request"
    );

    let r1_raw = host.post(&req);
    let topo_r1 = match serde_json::from_slice::<Reply>(&r1_raw).map_err(|e| e.to_string())? {
        Reply::DaoDoTopology(v) => v,
        other => return Err(format!("expected Reply::DaoDoTopology, got {other:?}")),
    };
    assert!(host.graph_cache().dao_topology_loaded());
    assert_eq!(topo_r1.node_count, 8_066);
    assert_eq!(topo_r1.edge_count, 8_933);

    let arc1 = host
        .graph_cache()
        .dao_topology()
        .ok_or_else(|| "expected cached topology arc".to_owned())?;
    let arc2 = host
        .graph_cache()
        .dao_topology()
        .ok_or_else(|| "expected cached topology arc on second read".to_owned())?;
    assert!(
        Arc::ptr_eq(&arc1, &arc2),
        "repeat reads must reuse cached Arc"
    );

    let r2_raw = host.post(&req);
    let topo_r2 = match serde_json::from_slice::<Reply>(&r2_raw).map_err(|e| e.to_string())? {
        Reply::DaoDoTopology(v) => v,
        other => return Err(format!("expected Reply::DaoDoTopology, got {other:?}")),
    };
    assert_eq!(topo_r1, topo_r2);

    // Reloading GameData must cleanly invalidate the cached topology and reflect the new data.
    let mut reloaded_gd = shared_gd()?.clone();
    reloaded_gd.dao_do_map.baseline = "v5-reloaded-test".to_owned();
    host.attach_game_data(Arc::new(reloaded_gd));
    assert!(
        !host.graph_cache().dao_topology_loaded(),
        "attach_game_data must invalidate cached DaoDoTopologyView"
    );
    let arc3 = host
        .graph_cache()
        .dao_topology()
        .ok_or_else(|| "expected rebuilt topology arc".to_owned())?;
    assert!(!Arc::ptr_eq(&arc1, &arc3));
    assert_eq!(arc3.baseline, "v5-reloaded-test");
    Ok(())
}

#[test]
fn t021_live_fight_playback_emits_only_valid_sfx_cues() -> Result<(), String> {
    let gd = shared_gd()?;
    let mut host = make_player_host(gd, 1, 10)?;
    let opp_id = PersonId::from_raw(2).ok_or_else(|| "nonzero opponent id".to_owned())?;
    host.db_mut().upsert_person(
        opp_id,
        PersonRecord {
            id: opp_id.to_string(),
            name: "Sparring Opponent".to_owned(),
            alive: true,
            is_player: false,
            age: 32.0,
            realm_index: 1,
            level: 11,
            level_peak: 11,
            vitality: 1.0,
            linh_can: Some(json!({ "elements": { "thuy": 80.0 } })),
            ..PersonRecord::default()
        },
    );
    let playback = run_live_practice_fight_with_graphs(
        "t021_probe".to_owned(),
        Some(&opp_id.to_string()),
        19,
        host.session(),
        host.db(),
        gd,
        CompileGraphs::default(),
    )?;
    assert!(
        !playback.sfx_cue_keys.is_empty(),
        "expected live fight to emit at least one SFX cue"
    );
    for cue in &playback.sfx_cue_keys {
        assert!(
            AudioCue::VALID_SFX_CUES.contains(&cue.as_str()),
            "sfx_cue_keys contains invalid cue '{cue}'"
        );
    }
    for row in &playback.log_rows {
        if let Some(cue) = row.sfx_cue_key.as_deref() {
            assert!(
                AudioCue::VALID_SFX_CUES.contains(&cue),
                "log row #{} ({}) emitted invalid SFX cue '{cue}'",
                row.index,
                row.kind
            );
        }
    }
    Ok(())
}

#[test]
fn rc_w4r8_02_realm_clamping_keystone_cluster_zero_and_fallback_arms() -> Result<(), String> {
    let gd = shared_gd()?;
    let graph = sim_rules::dao::tree::DaoDoGraph::from_map(&gd.dao_do_map)
        .map_err(|e| format!("DaoDoGraph: {e}"))?;
    let mi = sim_rules::dao::mastery::MasteryIndex::build(&graph, &gd.dao_do_masteries);

    // 1. Realm clamping for `< 0` (`-1` -> R0) and `>= 5` (`6` -> R4), under both `Some(gd)` and `None`.
    let cases = [
        (-1_i64, 20_u32, 20_u32, 2_u32, 40_u32, 0_u32),
        (6_i64, 30_000_u32, 30_000_u32, 2_u32, 60_000_u32, 40_000_u32),
    ];
    for (realm, exp_unit, exp_side, exp_mult, exp_way, exp_mastery) in cases {
        let mut host = make_player_host(gd, realm, 100)?;
        let view_gd = query_dao_do_state(&mut host)?;
        assert_eq!(
            view_gd.respec_unit_cost_lt,
            Some(exp_unit),
            "realm={realm} gd=Some"
        );
        assert_eq!(
            view_gd.side_tree_respec_cost_lt,
            Some(exp_side),
            "realm={realm} gd=Some"
        );
        assert_eq!(
            view_gd.way_respec_mult,
            Some(exp_mult),
            "realm={realm} gd=Some"
        );
        assert_eq!(
            view_gd.way_respec_cost_lt,
            Some(exp_way),
            "realm={realm} gd=Some"
        );
        assert_eq!(
            view_gd.mastery_reallocate_cost_lt,
            Some(exp_mastery),
            "realm={realm} gd=Some"
        );

        let pid = PersonId::from_raw(1).ok_or_else(|| "nonzero player id".to_owned())?;
        let mut db = WorldDb::default();
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                alive: true,
                is_player: true,
                realm_index: realm,
                tree_points: Some(100),
                ..PersonRecord::default()
            },
        );
        let session = SessionState {
            player_id: pid.to_string(),
            ..SessionState::default()
        };
        let view_no_gd = build_dao_do_state_cached(None, &session, &db, None, None, None, None)
            .ok_or_else(|| "expected DaoDoView without GameData".to_owned())?;
        assert_eq!(
            view_no_gd.respec_unit_cost_lt,
            Some(exp_unit),
            "realm={realm} gd=None"
        );
        assert_eq!(
            view_no_gd.side_tree_respec_cost_lt,
            Some(exp_side),
            "realm={realm} gd=None"
        );
        assert_eq!(
            view_no_gd.way_respec_mult,
            Some(exp_mult),
            "realm={realm} gd=None"
        );
        assert_eq!(
            view_no_gd.way_respec_cost_lt,
            Some(exp_way),
            "realm={realm} gd=None"
        );
        assert_eq!(
            view_no_gd.mastery_reallocate_cost_lt,
            Some(exp_mastery),
            "realm={realm} gd=None"
        );
    }

    // 2. Keystone-only cluster (`9147` / node `2892`): opening it creates no slot,
    //    and a stale `dao_do_masteries` entry yields `unlocked == false` under both
    //    `(Some(g), Some(mi))` and `(Some(g), None)`.
    let ks_node = gd
        .dao_do_map
        .nodes
        .iter()
        .find(|nd| nd.id == 2892 && nd.kind == "keystone" && nd.cluster == Some(9147))
        .or_else(|| {
            gd.dao_do_map
                .nodes
                .iter()
                .find(|nd| nd.kind == "keystone" && nd.cluster.is_some())
        })
        .ok_or_else(|| "expected keystone node with cluster".to_owned())?;
    let ks_cid = ks_node
        .cluster
        .ok_or_else(|| "expected keystone cluster id".to_owned())?;

    let pid = PersonId::from_raw(1).ok_or_else(|| "nonzero player id".to_owned())?;
    let mut db = WorldDb::default();
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            alive: true,
            is_player: true,
            realm_index: 2,
            tree_nodes: vec![ks_node.id],
            ..PersonRecord::default()
        },
    );
    let session = SessionState {
        player_id: pid.to_string(),
        ..SessionState::default()
    };
    let v_ks_clean =
        build_dao_do_state_cached(None, &session, &db, Some(gd), Some(&graph), Some(&mi), None)
            .ok_or_else(|| "expected DaoDoView for keystone node".to_owned())?;
    assert!(
        v_ks_clean.masteries.iter().all(|m| m.cluster_id != ks_cid),
        "opening keystone-only cluster {ks_cid} must not emit a mastery slot"
    );

    if let Some(p) = db.people.get_mut(pid) {
        p.dao_do_masteries = Some(json!({ ks_cid.to_string(): "stale_mastery" }));
    }
    let v_ks_stale_mi =
        build_dao_do_state_cached(None, &session, &db, Some(gd), Some(&graph), Some(&mi), None)
            .ok_or_else(|| "expected DaoDoView for stale keystone mastery".to_owned())?;
    let stale_slot_mi = v_ks_stale_mi
        .masteries
        .iter()
        .find(|m| m.cluster_id == ks_cid)
        .ok_or_else(|| "expected stale keystone slot with mi".to_owned())?;
    assert!(!stale_slot_mi.unlocked);
    assert_eq!(stale_slot_mi.open_nodes_in_cluster, 0);

    let v_ks_stale_no_mi =
        build_dao_do_state_cached(None, &session, &db, Some(gd), Some(&graph), None, None)
            .ok_or_else(|| "expected DaoDoView for stale keystone mastery (no mi)".to_owned())?;
    let stale_slot_no_mi = v_ks_stale_no_mi
        .masteries
        .iter()
        .find(|m| m.cluster_id == ks_cid)
        .ok_or_else(|| "expected stale keystone slot without mi".to_owned())?;
    assert!(!stale_slot_no_mi.unlocked);
    assert_eq!(stale_slot_no_mi.open_nodes_in_cluster, 0);

    // 3. Cluster `0` (Chaos center, `cluster == Some(0)`, nodes `680..=689`):
    //    verify `Some(0)` is never dropped as falsy and toggles `unlocked: false -> true`.
    let c0_small = gd
        .dao_do_map
        .nodes
        .iter()
        .find(|nd| nd.cluster == Some(0) && nd.kind == "small")
        .map(|nd| nd.id)
        .ok_or_else(|| "expected cluster 0 small node".to_owned())?;
    let c0_notable = gd
        .dao_do_map
        .nodes
        .iter()
        .find(|nd| nd.cluster == Some(0) && nd.kind == "notable")
        .map(|nd| nd.id)
        .ok_or_else(|| "expected cluster 0 notable node".to_owned())?;

    if let Some(p) = db.people.get_mut(pid) {
        p.dao_do_masteries = None;
        p.tree_nodes = vec![c0_small];
    }
    let v_c0_small =
        build_dao_do_state_cached(None, &session, &db, Some(gd), Some(&graph), Some(&mi), None)
            .ok_or_else(|| "expected DaoDoView for cluster 0 small".to_owned())?;
    let s_c0_small = v_c0_small
        .masteries
        .iter()
        .find(|m| m.cluster_id == 0)
        .ok_or_else(|| "cluster 0 must not be dropped as falsy".to_owned())?;
    assert_eq!(s_c0_small.open_nodes_in_cluster, 1);
    assert!(!s_c0_small.unlocked);

    if let Some(p) = db.people.get_mut(pid) {
        p.tree_nodes = vec![c0_small, c0_notable];
    }
    let v_c0_notable =
        build_dao_do_state_cached(None, &session, &db, Some(gd), Some(&graph), Some(&mi), None)
            .ok_or_else(|| "expected DaoDoView for cluster 0 notable".to_owned())?;
    let s_c0_notable = v_c0_notable
        .masteries
        .iter()
        .find(|m| m.cluster_id == 0)
        .ok_or_else(|| "cluster 0 notable slot missing".to_owned())?;
    assert_eq!(s_c0_notable.open_nodes_in_cluster, 2);
    assert!(s_c0_notable.unlocked);

    // 4. `(Some(g), None)` notable fallback arm & `(None, None)` -> `unlocked == false`.
    let v_fallback_no_mi =
        build_dao_do_state_cached(None, &session, &db, Some(gd), Some(&graph), None, None)
            .ok_or_else(|| "expected DaoDoView (Some(g), None)".to_owned())?;
    let s_no_mi = v_fallback_no_mi
        .masteries
        .iter()
        .find(|m| m.cluster_id == 0)
        .ok_or_else(|| "cluster 0 missing under (Some(g), None)".to_owned())?;
    assert!(s_no_mi.unlocked);
    assert_eq!(s_no_mi.group_id, "");

    if let Some(p) = db.people.get_mut(pid) {
        p.dao_do_masteries = Some(json!({ "0": "stale_mastery" }));
    }
    let v_fallback_none_none =
        build_dao_do_state_cached(None, &session, &db, None, None, None, None)
            .ok_or_else(|| "expected DaoDoView (None, None)".to_owned())?;
    let s_none_none = v_fallback_none_none
        .masteries
        .iter()
        .find(|m| m.cluster_id == 0)
        .ok_or_else(|| "cluster 0 stale mastery missing under (None, None)".to_owned())?;
    assert!(!s_none_none.unlocked);
    assert_eq!(s_none_none.open_nodes_in_cluster, 0);
    Ok(())
}
