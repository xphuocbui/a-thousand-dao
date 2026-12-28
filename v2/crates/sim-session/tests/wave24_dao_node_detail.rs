//! Wave 24 integration tests for authoritative Dao Do node hover cards,
//! Cluster Mastery hover cards, 301-Way node enrichment, and `dao_node:` tooltip fallback
//! on real `assets/data/` (`dao_do_map.json`, `dao_do_masteries.json`, `dao.json`,
//! `combat_effects.json`, `dao_do_capabilities.json`).

use std::error::Error;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::json;
use sim_api::{Command, Reply, ViewReq, WireRequest};
use sim_core::{OrdMap, PersonId};
use sim_data::{FsAssetSource, GameData, PersonRecord};
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::{RootState, VariantMeta};
use sim_session::SimHost;

type TestResult = Result<(), Box<dyn Error>>;

fn load_real_game_data() -> Result<Arc<GameData>, Box<dyn Error>> {
    let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    Ok(Arc::new(GameData::load(&FsAssetSource::new(
        data_dir, None,
    ))?))
}

fn post_view(host: &mut SimHost, view: ViewReq) -> Result<Reply, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn make_person(
    id: &str,
    realm_index: i64,
    level: i64,
    linh_can: serde_json::Value,
    tree_nodes: Vec<u32>,
) -> PersonRecord {
    PersonRecord {
        id: id.to_owned(),
        name: "Test Cultivator".to_owned(),
        alive: true,
        is_player: true,
        realm_index,
        level,
        level_peak: level,
        linh_can: Some(linh_can),
        tree_nodes,
        tree_points: Some(20),
        ..PersonRecord::default()
    }
}

fn host_with_person(gd: Arc<GameData>, person: PersonRecord) -> Result<SimHost, Box<dyn Error>> {
    let pid_str = person.id.clone();
    let pid: PersonId = pid_str.parse()?;
    let mut host = SimHost::new(24_001);
    host.attach_game_data(gd);
    host.db_mut().upsert_person(pid, person);
    host.session_mut().player_id = pid_str;
    Ok(host)
}

#[test]
fn dao_do_node_detail_scales_mods_preserves_scope_and_aggregates_multistep_route() -> TestResult {
    let gd = load_real_game_data()?;
    // Fire start is #36; Fire purity 60 -> owned base 0.5 + 0.60 = 1.10 scale in `el:hoa`.
    let player = make_person(
        "p1",
        2,
        24,
        json!({ "elements": { "hoa": 60.0 }, "variants": {}, "road": {} }),
        vec![36],
    );
    let mut host = host_with_person(gd.clone(), player)?;

    let Reply::DaoDoNodeDetail(detail) = post_view(
        &mut host,
        ViewReq::DaoDoNodeDetail {
            node_id: 693,
            pending_nodes: vec![],
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoDoNodeDetail");
    };

    let graph = DaoDoGraph::from_game_data(&gd)?;
    let meta = VariantMeta::from_game_data(&gd);
    let mut root = RootState::default();
    root.elements.insert("hoa".to_owned(), 60.0);
    let expected_scale =
        graph.node_scale(693, &root, &meta, f64::from(gd.dao_do_tree.chaos_gate_purity));

    assert_eq!(detail.node_id, 693);
    assert_eq!(detail.name, "Fire Start (Hỏa Khởi)");
    assert_eq!(detail.node_kind, "notable");
    assert_eq!(detail.area, "el:hoa");
    assert!((detail.scale - expected_scale).abs() < 1e-9);
    assert!(
        detail.ok,
        "expected reachable route from #36 to #693: {:?}",
        detail.reason
    );
    assert!(
        detail.route.len() > 1,
        "expected multi-step route to #693, got {:?}",
        detail.route
    );
    assert_eq!(detail.route_cost, detail.route.len() as u32);
    assert_eq!(detail.route.last().copied(), Some(693));

    // Scoped `attack_pct` mod preserves `["hoa"]` and multiplies value by `scale`.
    let atk_mod = detail
        .mods
        .iter()
        .find(|m| m.stat == "attack_pct")
        .ok_or("missing attack_pct mod on #693")?;
    assert_eq!(atk_mod.scope, vec!["hoa".to_owned()]);
    assert!((atk_mod.value - 6.0 * expected_scale).abs() < 1e-9);

    // Multi-step `route_net_mods` aggregates scaled mods along the entire route.
    assert!(
        !detail.route_net_mods.is_empty(),
        "multi-step route should populate route_net_mods"
    );
    let net_than_hon = detail
        .route_net_mods
        .iter()
        .find(|m| m.stat == "than_hon" && m.scope.is_empty())
        .ok_or("missing aggregated than_hon on route to #693")?;
    let node_than_hon = detail
        .mods
        .iter()
        .find(|m| m.stat == "than_hon")
        .ok_or("missing than_hon on #693")?;
    assert!(
        net_than_hon.value > node_than_hon.value,
        "route_net_mods should sum intermediate small nodes + #693"
    );

    // Cluster mastery hint attached for cluster 1 (`cult_talents` via dominant `than_hon` marks).
    let hint = detail
        .cluster_mastery
        .ok_or("missing cluster mastery hint on #693")?;
    assert_eq!(hint.cluster_id, 1);
    assert_eq!(hint.group_id, "cult_talents");
    assert!(!hint.unlocked);
    assert!(!hint.option_names.is_empty());
    assert!(detail.breakthrough_raw_pp.is_none());
    assert!(detail.breakthrough_curved_pp.is_none());
    Ok(())
}

#[test]
fn dao_do_node_detail_road_grants_and_chaos_gate_locked_vs_open() -> TestResult {
    let gd = load_real_game_data()?;

    // 1. Locked Chaos gate: single Fire root cannot enter Chaos road #1.
    let locked_player = make_person(
        "p1",
        2,
        24,
        json!({ "elements": { "hoa": 50.0 }, "variants": {}, "road": {} }),
        vec![36],
    );
    let mut locked_host = host_with_person(gd.clone(), locked_player)?;

    let Reply::DaoDoNodeDetail(locked_1) = post_view(
        &mut locked_host,
        ViewReq::DaoDoNodeDetail {
            node_id: 1,
            pending_nodes: vec![],
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoDoNodeDetail");
    };
    assert!(locked_1.gated);
    assert!(!locked_1.gate_open);
    assert!(!locked_1.ok);
    assert!(
        locked_1
            .reason
            .as_deref()
            .is_some_and(|r| r.contains("Chaos")),
        "expected Chaos gate refusal, got {:?}",
        locked_1.reason
    );
    assert_eq!(locked_1.grants.len(), 5, "node #1 grants all 5 base elements");
    let rp = gd.dao_do_tree.road_purity;
    assert!(
        locked_1
            .grants
            .iter()
            .all(|g| (g.amount - 1.0 * rp).abs() < 1e-9)
    );

    // Adjacent non-Chaos road #42 from Fire start #36 previews `hoa` purity `50 -> 50 + rp`.
    let Reply::DaoDoNodeDetail(road_42) = post_view(
        &mut locked_host,
        ViewReq::DaoDoNodeDetail {
            node_id: 42,
            pending_nodes: vec![],
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoDoNodeDetail");
    };
    assert!(road_42.ok);
    assert_eq!(road_42.route, vec![42]);
    let hoa_preview = road_42
        .route_purity_previews
        .iter()
        .find(|p| p.element == "hoa")
        .ok_or("missing hoa purity preview on road #42")?;
    assert!((hoa_preview.now - 50.0).abs() < 1e-9);
    assert!((hoa_preview.after - (50.0 + rp)).abs() < 1e-9);

    // 2. Open Chaos gate: Primordial Chaos root starting at Chaos start #0 reaches road #1.
    let chaos_player = make_person(
        "p2",
        2,
        24,
        json!({
            "elements": { "moc": 40.0, "hoa": 40.0, "tho": 40.0, "kim": 40.0, "thuy": 40.0 },
            "variants": { "hon_don": 70.0 },
            "road": {}
        }),
        vec![0],
    );
    let mut chaos_host = host_with_person(gd.clone(), chaos_player)?;
    let Reply::DaoDoNodeDetail(open_1) = post_view(
        &mut chaos_host,
        ViewReq::DaoDoNodeDetail {
            node_id: 1,
            pending_nodes: vec![],
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoDoNodeDetail");
    };
    assert!(open_1.gated);
    assert!(open_1.gate_open);
    assert!(open_1.ok, "Chaos root should reach #1: {:?}", open_1.reason);
    assert_eq!(open_1.route_purity_previews.len(), 5);
    for prev in &open_1.route_purity_previews {
        assert!((prev.now - 40.0).abs() < 1e-9);
        assert!((prev.after - (40.0 + rp)).abs() < 1e-9);
    }

    // Tooltip fallback for unlabeled road node #1 never returns an empty title.
    let Reply::TooltipDetail(tip) = post_view(
        &mut chaos_host,
        ViewReq::TooltipDetail {
            key: "dao_node:1".to_owned(),
        },
    )?
    else {
        panic!("expected TooltipDetail");
    };
    assert!(
        !tip.title.trim().is_empty(),
        "dao_node:1 tooltip title must not be empty"
    );
    Ok(())
}

#[test]
fn dao_do_node_detail_keystone_effect_rule_closes_and_capability_realm_min() -> TestResult {
    let gd = load_real_game_data()?;

    // Realm 0 (Qi Refining) cannot allocate capability notable #2283 (`cap = 11`, needs Core Formation).
    let low_realm = make_person(
        "p1",
        0,
        5,
        json!({ "elements": { "hoa": 50.0 }, "variants": {}, "road": {} }),
        vec![36],
    );
    let mut host = host_with_person(gd.clone(), low_realm)?;

    // Keystone #2892 Ever-Burning Furnace: inline `effect_rule` + `closes`.
    let Reply::DaoDoNodeDetail(furnace) = post_view(
        &mut host,
        ViewReq::DaoDoNodeDetail {
            node_id: 2892,
            pending_nodes: vec![],
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoDoNodeDetail");
    };
    assert_eq!(furnace.node_kind, "keystone");
    assert_eq!(
        furnace.effect.as_deref(),
        Some("Ever-Burning Furnace (Vĩnh Nhiên Lô)")
    );
    assert!(
        furnace
            .effect_rule
            .as_deref()
            .is_some_and(|r| r.contains("Burn") && r.contains("linh lực")),
        "expected inline combat_effects rule for Ever-Burning Furnace, got {:?}",
        furnace.effect_rule
    );
    assert_eq!(furnace.closes.as_deref(), Some("linh lực regeneration 0"));

    // Capability notable #2283: `cap_desc` + `realm_min` refusal reason.
    let Reply::DaoDoNodeDetail(cap_node) = post_view(
        &mut host,
        ViewReq::DaoDoNodeDetail {
            node_id: 2283,
            pending_nodes: vec![],
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoDoNodeDetail");
    };
    assert_eq!(cap_node.cap_id, Some(11));
    assert!(cap_node.cap_name.as_deref().is_some_and(|s| !s.is_empty()));
    assert!(cap_node.cap_desc.as_deref().is_some_and(|s| !s.is_empty()));
    assert!(!cap_node.ok);
    assert!(
        cap_node
            .reason
            .as_deref()
            .is_some_and(|r| r.contains("capability notable needs")),
        "expected realm_min refusal reason, got {:?}",
        cap_node.reason
    );

    // Breakthrough-bearing node #705 populates soft-knee raw & curved breakthrough extras.
    let Reply::DaoDoNodeDetail(bt_node) = post_view(
        &mut host,
        ViewReq::DaoDoNodeDetail {
            node_id: 705,
            pending_nodes: vec![],
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoDoNodeDetail");
    };
    let raw_pp = bt_node
        .breakthrough_raw_pp
        .ok_or("missing breakthrough_raw_pp on #705")?;
    let curved_pp = bt_node
        .breakthrough_curved_pp
        .ok_or("missing breakthrough_curved_pp on #705")?;
    assert!(curved_pp <= raw_pp + 1e-9);
    Ok(())
}

#[test]
fn dao_do_cluster_mastery_and_respec_preview_match_live_rules() -> TestResult {
    let gd = load_real_game_data()?;
    let mut player = make_person(
        "p1",
        2,
        24,
        json!({ "elements": { "hoa": 60.0 }, "variants": {}, "road": {} }),
        vec![36, 42],
    );
    player.dao_do_masteries = Some(json!({}));
    let mut host = host_with_person(gd.clone(), player)?;

    // Leaf #42 is unallocatable as a single leaf; start #36 is not.
    let Reply::DaoDoNodeDetail(leaf_42) = post_view(
        &mut host,
        ViewReq::DaoDoNodeDetail {
            node_id: 42,
            pending_nodes: vec![],
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoDoNodeDetail");
    };
    assert!(leaf_42.open);
    assert!(leaf_42.can_unallocate_leaf);
    assert_eq!(leaf_42.subtree_respec_count, 1);
    assert!(leaf_42.unallocate_cost_lt > 0);
    assert_eq!(leaf_42.subtree_respec_pills, 1);

    let Reply::DaoDoNodeDetail(start_36) = post_view(
        &mut host,
        ViewReq::DaoDoNodeDetail {
            node_id: 36,
            pending_nodes: vec![],
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoDoNodeDetail");
    };
    assert!(start_36.open);
    assert!(!start_36.can_unallocate_leaf);

    // Cluster 1 locked when #693 not open/pending, unlocked when #693 is staged in `pending_nodes`.
    let Reply::DaoDoClusterMastery(cm_locked) = post_view(
        &mut host,
        ViewReq::DaoDoClusterMastery {
            cluster_id: 1,
            pending_nodes: vec![],
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoDoClusterMastery");
    };
    assert!(cm_locked.valid);
    assert_eq!(cm_locked.group_id, "cult_talents");
    assert!(!cm_locked.unlocked);
    assert!(cm_locked.budget > 0);
    assert_eq!(cm_locked.remaining_points, cm_locked.budget);
    assert!(!cm_locked.options.is_empty());
    assert!(cm_locked.options.iter().all(|o| !o.selectable));

    let Reply::DaoDoClusterMastery(cm_staged) = post_view(
        &mut host,
        ViewReq::DaoDoClusterMastery {
            cluster_id: 1,
            pending_nodes: vec![693],
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoDoClusterMastery");
    };
    assert!(cm_staged.unlocked);
    assert!(
        cm_staged.options.iter().any(|o| o.selectable),
        "staged notable #693 should unlock selectable mastery options"
    );
    Ok(())
}

#[test]
fn dao_way_graph_enriches_effect_rule_closes_scoped_mods_avatar_scale_and_shared_minor()
-> TestResult {
    let gd = load_real_game_data()?;

    // Find a shared minor effect held by two different Ways in live `dao.json`.
    let mut minor_ways: OrdMap<String, Vec<(String, u32)>> = OrdMap::new();
    for (_, wid, wdef) in gd.dao_ways.iter() {
        for nd in &wdef.nodes {
            if nd.effect_tier.as_deref() == Some("minor")
                && let Some(eff) = nd.effect.as_deref().filter(|s| !s.is_empty())
            {
                let key = eff.to_owned();
                if let Some(list) = minor_ways.get_mut(&key) {
                    if !list.iter().any(|(w, _)| w == wid) {
                        list.push((wid.to_owned(), nd.local_id));
                    }
                } else {
                    minor_ways.insert(key, vec![(wid.to_owned(), nd.local_id)]);
                }
            }
        }
    }
    let (shared_eff, (holder_way, holder_node), (other_way, other_node)) = minor_ways
        .iter()
        .find_map(|(eff, list)| {
            (list.len() >= 2).then(|| (eff.clone(), list[0].clone(), list[1].clone()))
        })
        .ok_or("missing shared minor effect across two Ways in dao.json")?;

    // Player holds `hoa` as their Avatar 5th Way (`0.5x` mod scale!) and holds `holder_node` in `holder_way`.
    let mut player = make_person(
        "p1",
        3,
        35,
        json!({ "elements": { "hoa": 70.0 }, "variants": {}, "road": {} }),
        vec![36],
    );
    player.avatar_way_id = Some("hoa".to_owned());
    player.ways_unlocked = Some(json!(["hoa", holder_way, other_way]));
    player.way_nodes_open = Some(json!({
        holder_way.clone(): [0, holder_node],
        other_way.clone(): [0],
    }));
    let mut host = host_with_person(gd.clone(), player)?;

    // 1. Inspect `hoa` Way graph: `effect_rule`, `closes`, `facet`, scoped `mods` scaled by `0.5`!
    let Reply::DaoWayGraph(hoa_graph) = post_view(
        &mut host,
        ViewReq::DaoWayGraph {
            way_id: "hoa".to_owned(),
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoWayGraph");
    };
    let furnace_node = hoa_graph
        .nodes
        .iter()
        .find(|n| n.effect.as_deref() == Some("The Furnace Never Cools"))
        .ok_or("missing The Furnace Never Cools node in hoa")?;
    assert!(
        furnace_node
            .effect_rule
            .as_deref()
            .is_some_and(|r| r.contains("Fire")),
        "expected inline combat_effects rule on Way node, got {:?}",
        furnace_node.effect_rule
    );
    assert!(
        furnace_node
            .closes
            .as_deref()
            .is_some_and(|c| c.contains("25%")),
        "expected closes text on The Furnace Never Cools, got {:?}",
        furnace_node.closes
    );
    assert!(
        furnace_node
            .facet
            .as_deref()
            .is_some_and(|f| !f.is_empty()),
        "expected non-empty facet name"
    );

    // Verify Avatar 0.5x scaling and `scope` preservation against raw `dao.json` definition.
    let raw_hoa = gd.dao_ways.get_by_key("hoa").ok_or("missing hoa def")?;
    let (scoped_nid, raw_mod) = raw_hoa
        .nodes
        .iter()
        .find_map(|nd| {
            let row = nd.mod_row.and_then(|r| raw_hoa.mods.get(r as usize))?;
            row.iter()
                .find(|m| !m.scope.is_empty() && m.value.abs() > 1e-9)
                .map(|m| (nd.local_id, m.clone()))
        })
        .ok_or("missing scoped mod node in hoa")?;
    let dto_node = hoa_graph
        .nodes
        .iter()
        .find(|n| n.id == scoped_nid)
        .ok_or("missing dto node for scoped_nid")?;
    let dto_mod = dto_node
        .mods
        .as_deref()
        .unwrap_or(&[])
        .iter()
        .find(|m| m.stat == raw_mod.stat && m.scope == raw_mod.scope)
        .ok_or("missing matching scoped mod on DaoWayGraphNodeDto")?;
    assert!(
        (dto_mod.value - raw_mod.value * 0.5).abs() < 1e-9,
        "expected Avatar 0.5x scaled mod value {}, got {}",
        raw_mod.value * 0.5,
        dto_mod.value
    );

    // 2. Inspect `dan` Way for a `not_run` non-combat effect (`Furnace Hand`).
    let Reply::DaoWayGraph(dan_graph) = post_view(
        &mut host,
        ViewReq::DaoWayGraph {
            way_id: "dan".to_owned(),
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoWayGraph");
    };
    let furnace_hand = dan_graph
        .nodes
        .iter()
        .find(|n| n.effect.as_deref() == Some("Furnace Hand"))
        .ok_or("missing Furnace Hand in dan")?;
    assert_eq!(
        furnace_hand.not_run,
        Some(true),
        "Furnace Hand should have not_run = true"
    );
    assert!(furnace_hand.effect_rule.is_some());

    // 3. Inspect `other_way` for `shared_minor_source_way == Some(holder_way)` on `other_node`.
    let Reply::DaoWayGraph(other_graph) = post_view(
        &mut host,
        ViewReq::DaoWayGraph {
            way_id: other_way.clone(),
            person_id: None,
        },
    )?
    else {
        panic!("expected DaoWayGraph");
    };
    let shared_dto = other_graph
        .nodes
        .iter()
        .find(|n| n.id == other_node)
        .ok_or("missing shared minor node")?;
    assert_eq!(shared_dto.effect.as_deref(), Some(shared_eff.as_str()));
    assert_eq!(shared_dto.effect_tier.as_deref(), Some("minor"));
    assert_eq!(
        shared_dto.shared_minor_source_way.as_deref(),
        Some(holder_way.as_str())
    );

    // Sanity-check Ping still works cleanly alongside new views.
    let ping_req = serde_json::to_vec(&WireRequest::Command {
        command: Command::Ping {
            nonce: Some("w24".to_owned()),
        },
        locale: None,
    })?;
    let ping_reply: Reply = serde_json::from_slice(&host.post(&ping_req))?;
    assert!(matches!(ping_reply, Reply::Pong { .. }));
    Ok(())
}
