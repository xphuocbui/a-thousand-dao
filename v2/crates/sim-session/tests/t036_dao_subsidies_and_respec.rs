//! Integration tests for `T-036`:
//! - Qi Refining (`realm_index == 0`) Cluster Mastery slot (`budget_by_realm = [1, 1, 2, 4, 8]`).
//! - Way Glimpse Insight subsidy (free non-start Way node with strict `DaoPointBudget` conservation).
//! - Natal Side-Tree point subsidy (`natal_item_id` free ranks + no free-point minting on refund/respec).
//! - Breakthrough free respec tokens (`+1` per major realm breakthrough) and free Qi Refining respec (`0 LT`).
//! - Additive `PlayerHudSummaryView` / `DaoDoView` wire fields (`unspent_dao_points`, `free_respec_tokens`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{Command, DaoDoNodeDetailView, DaoDoView, PlayerHudSummaryView, Reply, ViewReq};
use sim_core::{IdKey, ItemId, OrdMap, PersonId};
use sim_data::{FsAssetSource, GameData, ItemRecord, PersonRecord};
use sim_rules::cultivation::attempt::enter_next_realm;
use sim_rules::dao::mastery::{DEFAULT_BUDGET_BY_REALM, MasteryIndex};
use sim_rules::dao::side_tree::refund_item_tree;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::way::{DaoWayCatalog, respec_cost_lt as way_respec_cost_lt};
use sim_rules::dao::{
    DaoPointBudget, NATAL_SIDE_TREE_FREE_ALLOWANCE, WAY_GLIMPSE_INSIGHT_SUBSIDY_NODES,
    free_respec_tokens, set_free_respec_tokens,
};
use sim_session::SimHost;
use sim_session::views::dao::build_dao_do_state_cached;
use sim_state::{Holder, MoneyCause, SessionState, WorldDb};

type TestRes<T = ()> = Result<T, String>;

fn data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data")
}

fn shared_gd() -> TestRes<&'static GameData> {
    static GD: OnceLock<Result<GameData, String>> = OnceLock::new();
    GD.get_or_init(|| {
        GameData::load(&FsAssetSource::new(data_dir(), None))
            .map_err(|e| format!("load GameData: {e}"))
    })
    .as_ref()
    .map_err(Clone::clone)
}

fn make_host(gd: &GameData, person: PersonRecord, start_lt: f64) -> TestRes<(SimHost, PersonId)> {
    make_host_seeded(36_001, gd, person, start_lt)
}

fn make_host_seeded(
    seed: u64,
    gd: &GameData,
    person: PersonRecord,
    start_lt: f64,
) -> TestRes<(SimHost, PersonId)> {
    let mut host = SimHost::new(seed);
    host.attach_game_data(Arc::new(gd.clone()));
    let pid = PersonId::from_raw(1).ok_or_else(|| "nonzero person id".to_owned())?;
    let mut db = WorldDb::default();
    let mut p = person;
    p.id = pid.to_string();
    p.alive = true;
    p.is_player = true;
    db.upsert_person(pid, p);
    db.ledger.set_player_id_raw(Some(pid));
    if start_lt > 0.0 {
        db.ledger
            .mint(
                &Holder::Player,
                start_lt,
                &MoneyCause::Custom("test_seed".to_owned()),
            )
            .map_err(|e| e.to_string())?;
    }
    host.install_world_state(
        1200,
        0,
        u64::from(pid.as_u32()),
        u64::from(pid.as_u32()),
        db,
        false,
    );
    Ok((host, pid))
}

#[cfg(test)]
fn send_cmd(host: &mut SimHost, command: Command) -> Reply {
    let Ok(req) = serde_json::to_vec(&sim_api::WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    }) else {
        panic!("serialize WireRequest::Command");
    };
    let raw = host.post(&req);
    match serde_json::from_slice::<Reply>(&raw) {
        Ok(r) => r,
        Err(e) => panic!("deserialize Reply: {e}"),
    }
}

fn view_dao(host: &mut SimHost) -> TestRes<DaoDoView> {
    let req = serde_json::to_vec(&sim_api::WireRequest::View {
        view: ViewReq::DaoDoState { person_id: None },
        locale: None,
    })
    .map_err(|e| e.to_string())?;
    let raw = host.post(&req);
    match serde_json::from_slice::<Reply>(&raw).map_err(|e| e.to_string())? {
        Reply::DaoDoState(v) => Ok(v),
        other => Err(format!("expected DaoDoState, got {other:?}")),
    }
}

fn view_node(host: &mut SimHost, node_id: u32) -> TestRes<DaoDoNodeDetailView> {
    let req = serde_json::to_vec(&sim_api::WireRequest::View {
        view: ViewReq::DaoDoNodeDetail {
            node_id,
            pending_nodes: vec![],
            person_id: None,
        },
        locale: None,
    })
    .map_err(|e| e.to_string())?;
    let raw = host.post(&req);
    match serde_json::from_slice::<Reply>(&raw).map_err(|e| e.to_string())? {
        Reply::DaoDoNodeDetail(v) => Ok(v),
        other => Err(format!("expected DaoDoNodeDetail, got {other:?}")),
    }
}

fn view_hud(host: &mut SimHost) -> TestRes<PlayerHudSummaryView> {
    let req = serde_json::to_vec(&sim_api::WireRequest::View {
        view: ViewReq::PlayerHudSummary { person_id: None },
        locale: None,
    })
    .map_err(|e| e.to_string())?;
    let raw = host.post(&req);
    match serde_json::from_slice::<Reply>(&raw).map_err(|e| e.to_string())? {
        Reply::PlayerHudSummary(v) => Ok(*v),
        other => Err(format!("expected PlayerHudSummary, got {other:?}")),
    }
}

fn assert_budget_conserved(v: &DaoDoView) {
    let b = DaoPointBudget::compute(v.budget.open, v.budget.side, v.budget.way, v.budget.unspent);
    assert!(b.is_conserved(), "budget not conserved: {:?}", v.budget);
    assert_eq!(v.budget.total, b.points_total);
    assert_eq!(v.unspent_dao_points, Some(v.budget.unspent));
}

type NotableClusterPick = (u32, u32, String);

fn find_two_notable_clusters(
    gd: &GameData,
    graph: &DaoDoGraph,
    mi: &MasteryIndex,
) -> TestRes<(NotableClusterPick, NotableClusterPick)> {
    let mut picked: Vec<(u32, u32, String)> = Vec::new();
    let mut used_groups: Vec<String> = Vec::new();
    for &cid in &mi.non_keystone_clusters {
        let Some(gid) = mi.cluster_group(cid) else {
            continue;
        };
        if used_groups.iter().any(|g| g == gid) {
            continue;
        }
        let Some(notables) = mi.cluster_notables.get(&cid) else {
            continue;
        };
        let Some(&nid) = notables.first() else {
            continue;
        };
        let Some(opt_id) = mi
            .option_ids_by_group
            .get(&gid.to_owned())
            .and_then(|v| v.first())
            .cloned()
        else {
            continue;
        };
        if graph.node(nid).is_some() {
            used_groups.push(gid.to_owned());
            picked.push((cid, nid, opt_id));
            if picked.len() == 2 {
                return Ok((picked[0].clone(), picked[1].clone()));
            }
        }
    }
    Err(format!(
        "could not find 2 distinct mastery clusters (found {}, groups={})",
        picked.len(),
        gd.dao_do_masteries.groups.len()
    ))
}

fn two_way_path_nodes(cat: &DaoWayCatalog, way_id: &str) -> TestRes<(u32, u32, u32)> {
    let w = cat
        .way(way_id)
        .ok_or_else(|| format!("missing way '{way_id}'"))?;
    let start = w.start_id;
    let first = *w
        .neighbors(start)
        .first()
        .ok_or_else(|| format!("way '{way_id}' start has no neighbors"))?;
    let second = w
        .neighbors(first)
        .iter()
        .copied()
        .find(|&nb| nb != start && nb != first)
        .or_else(|| {
            w.neighbors(start)
                .iter()
                .copied()
                .find(|&nb| nb != first && nb != start)
        })
        .ok_or_else(|| format!("way '{way_id}' lacks a 2nd reachable node"))?;
    Ok((start, first, second))
}

#[test]
fn t036_qi_refining_mastery_slot_and_budget_curve() -> TestRes {
    let gd = shared_gd()?;
    assert_eq!(gd.dao_do_masteries.budget_by_realm, vec![1, 1, 2, 4, 8]);
    assert_eq!(DEFAULT_BUDGET_BY_REALM, [1, 1, 2, 4, 8]);

    let graph = DaoDoGraph::from_map(&gd.dao_do_map).map_err(|e| e.to_string())?;
    let mi = MasteryIndex::build(&graph, &gd.dao_do_masteries);
    let ((c1, n1, o1), (c2, n2, o2)) = find_two_notable_clusters(gd, &graph, &mi)?;

    let (mut host, _pid) = make_host(
        gd,
        PersonRecord {
            realm_index: 0,
            level: 1,
            level_peak: 1,
            tree_nodes: vec![n1, n2],
            tree_points: Some(5),
            ..PersonRecord::default()
        },
        0.0,
    )?;

    let v0 = view_dao(&mut host)?;
    assert_eq!(v0.mastery_budget, Some(1));
    assert_eq!(v0.mastery_remaining, Some(1));

    // Allocating 1 mastery at Qi Refining succeeds and consumes the single slot.
    let r1 = send_cmd(
        &mut host,
        Command::DaoApplyMastery {
            cluster_id: c1,
            mastery_id: o1,
        },
    );
    assert!(matches!(r1, Reply::ActionAck { .. }), "got {r1:?}");
    let v1 = view_dao(&mut host)?;
    assert_eq!(v1.mastery_remaining, Some(0));

    // A 2nd distinct mastery exceeds Qi Refining's 1-slot budget.
    let r2 = send_cmd(
        &mut host,
        Command::DaoApplyMastery {
            cluster_id: c2,
            mastery_id: o2,
        },
    );
    match r2 {
        Reply::Error { error } => assert_eq!(error.code, "insufficient_points"),
        other => return Err(format!("expected insufficient_points, got {other:?}")),
    }

    // Fallback path without GameData also grants 1 mastery slot at Qi Refining.
    let pid = PersonId::from_raw(1).ok_or_else(|| "pid".to_owned())?;
    let mut db = WorldDb::default();
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            alive: true,
            is_player: true,
            realm_index: 0,
            ..PersonRecord::default()
        },
    );
    let sess = SessionState {
        player_id: pid.to_string(),
        ..SessionState::default()
    };
    let no_gd = build_dao_do_state_cached(None, &sess, &db, None, None, None, None)
        .ok_or_else(|| "expected view without gd".to_owned())?;
    assert_eq!(no_gd.mastery_budget, Some(1));
    assert_eq!(no_gd.mastery_remaining, Some(1));
    Ok(())
}

#[test]
fn t036_qi_refining_respec_is_free_and_preserves_tokens() -> TestRes {
    let gd = shared_gd()?;
    let start_id = *gd
        .dao_do_map
        .starts
        .get(&"hoa".to_owned())
        .ok_or_else(|| "missing hoa start".to_owned())?;
    let neighbor_id = gd
        .dao_do_map
        .edges
        .iter()
        .find_map(|e| {
            if e.from == start_id {
                Some(e.to)
            } else if e.to == start_id {
                Some(e.from)
            } else {
                None
            }
        })
        .ok_or_else(|| "missing neighbor of hoa start".to_owned())?;
    let graph = DaoDoGraph::from_map(&gd.dao_do_map).map_err(|e| e.to_string())?;
    let mi = MasteryIndex::build(&graph, &gd.dao_do_masteries);
    let ((c1, n1, o1), _) = find_two_notable_clusters(gd, &graph, &mi)?;

    let mut p = PersonRecord {
        realm_index: 0,
        level: 1,
        level_peak: 1,
        tree_nodes: vec![start_id, neighbor_id, n1],
        tree_points: Some(2),
        ..PersonRecord::default()
    };
    set_free_respec_tokens(&mut p, 1);
    let (mut host, pid) = make_host(gd, p, 0.0)?;

    let dao_v = view_dao(&mut host)?;
    assert_eq!(dao_v.respec_unit_cost_lt, Some(0));
    assert_eq!(dao_v.side_tree_respec_cost_lt, Some(0));
    assert_eq!(dao_v.way_respec_cost_lt, Some(0));
    assert_eq!(dao_v.mastery_reallocate_cost_lt, Some(0));
    assert_eq!(dao_v.free_respec_tokens, Some(1));

    let nd_v = view_node(&mut host, neighbor_id)?;
    assert_eq!(nd_v.unallocate_cost_lt, 0);
    assert_eq!(nd_v.subtree_respec_cost_lt, 0);

    // Subtree respec at realm 0 is 0 LT and does NOT consume the free respec token.
    let r_tree = send_cmd(
        &mut host,
        Command::DaoRespecSubtree {
            root_node_id: neighbor_id,
            pay_with_pill: false,
        },
    );
    assert!(matches!(r_tree, Reply::ActionAck { .. }), "got {r_tree:?}");

    // Allocate & unallocate mastery at realm 0: 0 LT and does NOT consume the token.
    if let Some(pl) = host.db_mut().people.get_mut(pid) {
        pl.tree_nodes = vec![start_id, n1];
    }
    let r_mast_add = send_cmd(
        &mut host,
        Command::DaoApplyMastery {
            cluster_id: c1,
            mastery_id: o1,
        },
    );
    assert!(
        matches!(r_mast_add, Reply::ActionAck { .. }),
        "got {r_mast_add:?}"
    );
    let r_mast = send_cmd(
        &mut host,
        Command::DaoUnallocateMastery {
            cluster_id: c1,
            pay_with_pill: false,
        },
    );
    assert!(matches!(r_mast, Reply::ActionAck { .. }), "got {r_mast:?}");

    // Side-tree shared-rank unallocate at realm 0 is 0 LT and does NOT consume the token.
    let plain_id = ItemId::from_raw(91).ok_or_else(|| "i91".to_owned())?;
    host.db_mut().upsert_item(
        plain_id,
        ItemRecord {
            id: plain_id.to_string(),
            name: Some("Qi Sword".to_owned()),
            owner_id: Some(pid.to_string()),
            kind: Some("artifact".to_owned()),
            base: Some("phi_kiem".to_owned()),
            grade: Some(2),
            ..ItemRecord::default()
        },
    );
    let plain_tid = format!("item:{plain_id}");
    let root_nid = view_dao(&mut host)?
        .side_trees
        .iter()
        .find(|t| t.tree_id == plain_tid)
        .and_then(|t| t.nodes.iter().find(|n| n.parents.is_empty()))
        .map(|n| n.id.clone())
        .ok_or_else(|| "missing plain root node".to_owned())?;
    let r_st_add = send_cmd(
        &mut host,
        Command::SideTreeApply {
            tree_id: plain_tid.clone(),
            node_id: root_nid.clone(),
        },
    );
    assert!(
        matches!(r_st_add, Reply::ActionAck { .. }),
        "got {r_st_add:?}"
    );
    let r_st_rm = send_cmd(
        &mut host,
        Command::SideTreeUnallocate {
            tree_id: plain_tid,
            node_id: root_nid,
            pay_with_pill: false,
        },
    );
    assert!(
        matches!(r_st_rm, Reply::ActionAck { .. }),
        "got {r_st_rm:?}"
    );

    // Way shared-node unallocate at realm 0 is 0 LT and does NOT consume the token.
    let way_cat = DaoWayCatalog::from_game_data(gd).map_err(|e| e.to_string())?;
    let (w_start, w_first, _) = two_way_path_nodes(&way_cat, "kim")?;
    if let Some(pl) = host.db_mut().people.get_mut(pid) {
        pl.ways_unlocked = Some(json!(["kim"]));
        pl.way_nodes_open = Some(json!({ "kim": [w_start, w_first] }));
        pl.tree_points = Some(2);
    }
    let r_way_rm = send_cmd(
        &mut host,
        Command::WayUnallocate {
            way_id: "kim".to_owned(),
            node_id: w_first,
            pay_with_pill: false,
        },
    );
    assert!(
        matches!(r_way_rm, Reply::ActionAck { .. }),
        "got {r_way_rm:?}"
    );

    let p_after = host
        .db()
        .people
        .get(pid)
        .ok_or_else(|| "player".to_owned())?;
    assert_eq!(free_respec_tokens(p_after), 1);
    assert_eq!(host.db().ledger.person_balance(pid), 0.0);
    assert!(graph.node(n1).is_some());
    Ok(())
}

#[test]
fn t036_way_glimpse_insight_subsidy_alloc_and_refund_conserve_budget() -> TestRes {
    let gd = shared_gd()?;
    let way_cat = DaoWayCatalog::from_game_data(gd).map_err(|e| e.to_string())?;
    let way_id = "kim";
    let (start, first, second) = two_way_path_nodes(&way_cat, way_id)?;
    let w_cost = sim_rules::dao::way::node_cost(gd);
    let expected_sub = w_cost * WAY_GLIMPSE_INSIGHT_SUBSIDY_NODES;

    let (mut host, pid) = make_host(
        gd,
        PersonRecord {
            realm_index: 1,
            level: 11,
            level_peak: 11,
            tree_points: Some(0),
            linh_can: Some(json!({ "elements": { "kim": 60.0 }, "variants": {}, "road": {} })),
            ..PersonRecord::default()
        },
        0.0,
    )?;
    host.session_mut().pending_way_glimpse = json!({
        "slot_key": "1",
        "realm": 1,
        "offers": [way_id],
        "offer": [way_id],
        "fixed_offer": true,
        "way_id": way_id,
    });

    // Accept glimpse -> grants Way Glimpse Insight subsidy (2 free pts).
    let r_unlock = send_cmd(
        &mut host,
        Command::WayApply {
            way_id: way_id.to_owned(),
            node_id: start,
        },
    );
    assert!(
        matches!(r_unlock, Reply::ActionAck { .. }),
        "got {r_unlock:?}"
    );
    let v_unlock = view_dao(&mut host)?;
    assert_budget_conserved(&v_unlock);
    assert_eq!(v_unlock.way_insight_subsidy_remaining, Some(expected_sub));
    let w_sum = v_unlock
        .unlocked_ways
        .iter()
        .find(|w| w.way_id == way_id)
        .ok_or_else(|| "missing unlocked way".to_owned())?;
    assert_eq!(w_sum.free_available, Some(expected_sub));
    assert_eq!(w_sum.free_spent, Some(0));
    assert_eq!(w_sum.free_remaining, Some(expected_sub));

    // Open 1st non-start node with ZERO shared tree_points using the subsidy.
    let r_first = send_cmd(
        &mut host,
        Command::WayApply {
            way_id: way_id.to_owned(),
            node_id: first,
        },
    );
    assert!(
        matches!(r_first, Reply::ActionAck { .. }),
        "got {r_first:?}"
    );
    let v_first = view_dao(&mut host)?;
    assert_budget_conserved(&v_first);
    assert_eq!(v_first.budget.way, 0);
    assert_eq!(v_first.budget.unspent, 0);
    assert_eq!(v_first.way_insight_subsidy_remaining, Some(0));

    // Grant 2 shared points and open a 2nd node -> charges 2 shared points.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.tree_points = Some(i64::from(w_cost));
    }
    let r_second = send_cmd(
        &mut host,
        Command::WayApply {
            way_id: way_id.to_owned(),
            node_id: second,
        },
    );
    assert!(
        matches!(r_second, Reply::ActionAck { .. }),
        "got {r_second:?}"
    );
    let v_second = view_dao(&mut host)?;
    assert_budget_conserved(&v_second);
    assert_eq!(v_second.budget.way, w_cost);
    assert_eq!(v_second.budget.unspent, 0);

    // Fund exact realm-1 way respec cost and unallocate the 2nd (shared) node first.
    let way_fee = way_respec_cost_lt(1, gd);
    host.db_mut()
        .ledger
        .mint(
            &Holder::Player,
            way_fee as f64,
            &MoneyCause::Custom("test_way_fee".to_owned()),
        )
        .map_err(|e| e.to_string())?;
    let r_un2 = send_cmd(
        &mut host,
        Command::WayUnallocate {
            way_id: way_id.to_owned(),
            node_id: second,
            pay_with_pill: false,
        },
    );
    assert!(matches!(r_un2, Reply::ActionAck { .. }), "got {r_un2:?}");
    let v_after_un2 = view_dao(&mut host)?;
    assert_budget_conserved(&v_after_un2);
    assert_eq!(v_after_un2.budget.unspent, w_cost);
    assert_eq!(v_after_un2.budget.way, 0);
    assert_eq!(host.db().ledger.person_balance(pid), 0.0);

    // Unallocating the 1st (subsidized) node costs 0 LT, refunds 0 shared pts, and restores subsidy.
    let r_un1 = send_cmd(
        &mut host,
        Command::WayUnallocate {
            way_id: way_id.to_owned(),
            node_id: first,
            pay_with_pill: false,
        },
    );
    assert!(matches!(r_un1, Reply::ActionAck { .. }), "got {r_un1:?}");
    let v_after_un1 = view_dao(&mut host)?;
    assert_budget_conserved(&v_after_un1);
    assert_eq!(v_after_un1.budget.unspent, w_cost);
    assert_eq!(
        v_after_un1.way_insight_subsidy_remaining,
        Some(expected_sub)
    );
    Ok(())
}

#[test]
fn t036_natal_side_tree_subsidy_and_no_refund_minting() -> TestRes {
    let gd = shared_gd()?;
    let natal_id = ItemId::from_raw(10).ok_or_else(|| "i10".to_owned())?;
    let plain_id = ItemId::from_raw(11).ok_or_else(|| "i11".to_owned())?;

    let (mut host, pid) = make_host(
        gd,
        PersonRecord {
            realm_index: 1,
            level: 11,
            level_peak: 11,
            tree_points: Some(0),
            natal_item_id: Some(natal_id.to_string()),
            ..PersonRecord::default()
        },
        0.0,
    )?;
    for (iid, name) in [(natal_id, "Natal Sword"), (plain_id, "Plain Sword")] {
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                name: Some(name.to_owned()),
                owner_id: Some(pid.to_string()),
                kind: Some("artifact".to_owned()),
                base: Some("phi_kiem".to_owned()),
                grade: Some(2),
                ..ItemRecord::default()
            },
        );
    }

    let v0 = view_dao(&mut host)?;
    assert_budget_conserved(&v0);
    let natal_tid = format!("item:{natal_id}");
    let plain_tid = format!("item:{plain_id}");
    let natal_dto = v0
        .side_trees
        .iter()
        .find(|t| t.tree_id == natal_tid)
        .ok_or_else(|| "missing natal side-tree".to_owned())?;
    let plain_dto = v0
        .side_trees
        .iter()
        .find(|t| t.tree_id == plain_tid)
        .ok_or_else(|| "missing plain side-tree".to_owned())?;
    assert_eq!(natal_dto.is_natal, Some(true));
    assert_eq!(natal_dto.free_available, NATAL_SIDE_TREE_FREE_ALLOWANCE);
    assert_eq!(natal_dto.free_remaining, NATAL_SIDE_TREE_FREE_ALLOWANCE);
    assert_eq!(plain_dto.is_natal, Some(false));
    assert_eq!(plain_dto.free_available, 0);

    let root_nid = natal_dto
        .nodes
        .iter()
        .find(|n| n.parents.is_empty())
        .map(|n| n.id.clone())
        .ok_or_else(|| "missing root node".to_owned())?;
    let child_nid = natal_dto
        .nodes
        .iter()
        .find(|n| n.parents.iter().any(|p| p == &root_nid))
        .map(|n| n.id.clone())
        .ok_or_else(|| "missing child node".to_owned())?;

    // Allocating 2 ranks on the Natal tree succeeds with 0 shared tree_points.
    let r_n1 = send_cmd(
        &mut host,
        Command::SideTreeApply {
            tree_id: natal_tid.clone(),
            node_id: root_nid.clone(),
        },
    );
    let r_n2 = send_cmd(
        &mut host,
        Command::SideTreeApply {
            tree_id: natal_tid.clone(),
            node_id: child_nid.clone(),
        },
    );
    assert!(matches!(r_n1, Reply::ActionAck { .. }), "got {r_n1:?}");
    assert!(matches!(r_n2, Reply::ActionAck { .. }), "got {r_n2:?}");

    // Non-natal artifact still rejects at 0 shared points.
    let r_plain = send_cmd(
        &mut host,
        Command::SideTreeApply {
            tree_id: plain_tid,
            node_id: root_nid,
        },
    );
    assert!(matches!(r_plain, Reply::Error { .. }), "got {r_plain:?}");

    let v1 = view_dao(&mut host)?;
    assert_budget_conserved(&v1);
    assert_eq!(v1.budget.side, 0);
    assert_eq!(v1.budget.unspent, 0);
    let natal_after = v1
        .side_trees
        .iter()
        .find(|t| t.tree_id == natal_tid)
        .ok_or_else(|| "missing natal side-tree after alloc".to_owned())?;
    assert_eq!(natal_after.free_spent, 2);
    assert_eq!(natal_after.free_remaining, 0);

    // Unallocating a free natal rank costs 0 LT and refunds 0 shared pts.
    let r_un = send_cmd(
        &mut host,
        Command::SideTreeUnallocate {
            tree_id: natal_tid.clone(),
            node_id: child_nid,
            pay_with_pill: false,
        },
    );
    assert!(matches!(r_un, Reply::ActionAck { .. }), "got {r_un:?}");
    let v2 = view_dao(&mut host)?;
    assert_budget_conserved(&v2);
    assert_eq!(v2.budget.unspent, 0);
    let natal_un = v2
        .side_trees
        .iter()
        .find(|t| t.tree_id == natal_tid)
        .ok_or_else(|| "missing natal side-tree after unalloc".to_owned())?;
    assert_eq!(natal_un.free_spent, 1);
    assert_eq!(natal_un.free_remaining, 1);

    // Permanently refunding the natal tree mints 0 shared Dao Do points.
    let mut ranks: OrdMap<String, OrdMap<String, u32>> = OrdMap::new();
    let mut inner = OrdMap::new();
    inner.insert("root".to_owned(), 1);
    inner.insert(sim_rules::dao::side_tree::META_FREE_SPENT.to_owned(), 1);
    ranks.insert(natal_tid, inner);
    let mut shared_pts = 0_u32;
    let res = refund_item_tree(&mut ranks, &mut shared_pts, &natal_id.to_string());
    assert!(res.removed);
    assert_eq!(res.refunded_points, 0);
    assert_eq!(shared_pts, 0);
    Ok(())
}

#[test]
fn t036_breakthrough_token_consumption_and_hud_badge_wire() -> TestRes {
    let gd = shared_gd()?;
    let start_id = *gd
        .dao_do_map
        .starts
        .get(&"hoa".to_owned())
        .ok_or_else(|| "missing hoa start".to_owned())?;
    let mut edges = gd.dao_do_map.edges.iter().filter_map(|e| {
        if e.from == start_id {
            Some(e.to)
        } else if e.to == start_id {
            Some(e.from)
        } else {
            None
        }
    });
    let leaf_a = edges.next().ok_or_else(|| "missing leaf_a".to_owned())?;
    let leaf_b = edges.next().ok_or_else(|| "missing leaf_b".to_owned())?;

    let mut p = PersonRecord {
        realm_index: 0,
        stage: 3,
        level: 10,
        level_peak: 10,
        tree_nodes: vec![start_id, leaf_a, leaf_b],
        tree_points: Some(4),
        ..PersonRecord::default()
    };
    let _ = enter_next_realm(&mut p, gd);
    assert_eq!(p.realm_index, 1);
    assert_eq!(free_respec_tokens(&p), 1);
    let expected_pts = p.tree_points.unwrap_or(0) as u32;

    let (mut host, pid) = make_host(gd, p, 0.0)?;
    let hud = view_hud(&mut host)?;
    assert_eq!(hud.unspent_dao_points, Some(expected_pts));
    assert_eq!(hud.free_respec_tokens, Some(1));

    let dao_v = view_dao(&mut host)?;
    assert_eq!(dao_v.free_respec_tokens, Some(1));
    assert_eq!(dao_v.unspent_dao_points, Some(expected_pts));
    assert_eq!(dao_v.respec_unit_cost_lt, Some(120));

    // At realm 1 with 0 LT and 1 free respec token, first respec succeeds & consumes the token.
    let r1 = send_cmd(
        &mut host,
        Command::DaoRespecSubtree {
            root_node_id: leaf_a,
            pay_with_pill: false,
        },
    );
    assert!(matches!(r1, Reply::ActionAck { .. }), "got {r1:?}");
    let hud_after = view_hud(&mut host)?;
    assert_eq!(hud_after.free_respec_tokens, Some(0));
    assert_eq!(hud_after.unspent_dao_points, Some(expected_pts + 1));
    assert_eq!(host.db().ledger.person_balance(pid), 0.0);

    // Second paid respec at realm 1 with 0 LT and 0 tokens fails with insufficient_stones.
    let r2 = send_cmd(
        &mut host,
        Command::DaoRespecSubtree {
            root_node_id: leaf_b,
            pay_with_pill: false,
        },
    );
    match r2 {
        Reply::Error { error } => assert_eq!(error.code, "insufficient_stones"),
        other => return Err(format!("expected insufficient_stones, got {other:?}")),
    }
    Ok(())
}

fn find_hoa_chain(gd: &GameData, len: usize) -> TestRes<Vec<u32>> {
    let graph = DaoDoGraph::from_map(&gd.dao_do_map).map_err(|e| e.to_string())?;
    let start_id = *gd
        .dao_do_map
        .starts
        .get(&"hoa".to_owned())
        .ok_or_else(|| "missing hoa start".to_owned())?;
    let mut stack = vec![(start_id, vec![start_id])];
    while let Some((cur, path)) = stack.pop() {
        if path.len() >= len {
            return Ok(path);
        }
        let ix = graph
            .to_dense(cur)
            .ok_or_else(|| "missing dense ix".to_owned())?;
        for &nb in graph.neighbors_dense(ix) {
            if let Some(&nid) = graph.dense_to_raw.get(nb as usize)
                && !path.contains(&nid)
            {
                let mut next = path.clone();
                next.push(nid);
                stack.push((nid, next));
            }
        }
    }
    Err(format!("wanted {len}-node path from hoa start"))
}

#[test]
fn t036_natal_reattune_and_unequip_revoke_free_ranks_preserve_shared_no_farming() -> TestRes {
    let gd = shared_gd()?;
    let i1 = ItemId::from_raw(20).ok_or_else(|| "i20".to_owned())?;
    let i2 = ItemId::from_raw(21).ok_or_else(|| "i21".to_owned())?;
    let npc = PersonId::from_raw(2).ok_or_else(|| "p2".to_owned())?;
    let i1_s = i1.to_string();
    let i2_s = i2.to_string();
    let t1 = format!("item:{i1_s}");
    let t2 = format!("item:{i2_s}");

    let (mut host, pid) = make_host(
        gd,
        PersonRecord {
            realm_index: 2,
            level: 41,
            level_peak: 41,
            tree_points: Some(1),
            equipped: Some(json!([i1_s, i2_s])),
            equip_slots: Some({
                let mut m = OrdMap::new();
                m.insert(i1_s.clone(), "weapon".to_owned());
                m.insert(i2_s.clone(), "armor".to_owned());
                m
            }),
            linh_can: Some(json!({ "elements": { "kim": 60.0 }, "variants": {}, "road": {} })),
            ..PersonRecord::default()
        },
        0.0,
    )?;
    host.db_mut().upsert_person(
        npc,
        PersonRecord {
            id: npc.to_string(),
            alive: true,
            realm_index: 2,
            ..PersonRecord::default()
        },
    );
    for (iid, name, base) in [(i1, "Blade One", "phi_kiem"), (i2, "Mail Two", "giap")] {
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                name: Some(name.to_owned()),
                owner_id: Some(pid.to_string()),
                kind: Some("artifact".to_owned()),
                base: Some(base.to_owned()),
                grade: Some(2),
                attack: Some(10.0),
                defense: Some(10.0),
                ..ItemRecord::default()
            },
        );
    }
    let attune = |h: &mut SimHost, id: &str| {
        if let Some(p) = h.db_mut().people.get_mut(pid) {
            p.season_time_used = Some(0.0);
        }
        h.session_mut().season_time_used = 0.0;
        send_cmd(
            h,
            Command::RefiningOp {
                op: "attune_natal".to_owned(),
                item_id: Some(id.to_owned()),
                recipe_id: None,
                tier: None,
                material_ids: vec![],
                extra_key: None,
                variant_elem: None,
                bound: None,
            },
        )
    };

    // Step A: Attune i1, spend 2 free + 1 shared rank (root -> keen_1 -> crit_2).
    let r_a1 = attune(&mut host, &i1_s);
    assert!(
        matches!(r_a1, Reply::ActionAck { .. }),
        "attune i1 got {r_a1:?}"
    );
    for nid in ["root", "keen_1", "crit_2"] {
        let r = send_cmd(
            &mut host,
            Command::SideTreeApply {
                tree_id: t1.clone(),
                node_id: nid.to_owned(),
            },
        );
        assert!(matches!(r, Reply::ActionAck { .. }), "i1:{nid} got {r:?}");
    }
    let v_pre = view_dao(&mut host)?;
    assert_budget_conserved(&v_pre);
    assert_eq!(v_pre.budget.side, 1);
    assert_eq!(v_pre.budget.unspent, 0);

    // Re-attune to i2 -> peels i1's 2 free ranks, preserves i1's 1 shared rank, mints 0 pts.
    let r_a2 = attune(&mut host, &i2_s);
    assert!(
        matches!(r_a2, Reply::ActionAck { .. }),
        "attune i2 got {r_a2:?}"
    );
    let v_sw = view_dao(&mut host)?;
    assert_budget_conserved(&v_sw);
    let d1 = v_sw
        .side_trees
        .iter()
        .find(|t| t.tree_id == t1)
        .ok_or_else(|| "missing t1".to_owned())?;
    let d2 = v_sw
        .side_trees
        .iter()
        .find(|t| t.tree_id == t2)
        .ok_or_else(|| "missing t2".to_owned())?;
    assert_eq!(d1.is_natal, Some(false));
    assert_eq!(d1.free_available, 0);
    assert_eq!(d1.free_spent, 0);
    assert_eq!(d1.points_spent, 1);
    assert_eq!(d2.is_natal, Some(true));
    assert_eq!(d2.free_available, 2);
    assert_eq!(v_sw.budget.side, 1);
    assert_eq!(v_sw.budget.unspent, 0);

    // Spend i2's 2 free ranks with 0 shared points; global sum of item free_spent == 2.
    let i2_root = d2
        .nodes
        .iter()
        .find(|n| n.parents.is_empty())
        .map(|n| n.id.clone())
        .ok_or_else(|| "i2 root".to_owned())?;
    let i2_child = d2
        .nodes
        .iter()
        .find(|n| n.parents.iter().any(|p| p == &i2_root))
        .map(|n| n.id.clone())
        .ok_or_else(|| "i2 child".to_owned())?;
    for nid in [&i2_root, &i2_child] {
        let r = send_cmd(
            &mut host,
            Command::SideTreeApply {
                tree_id: t2.clone(),
                node_id: nid.clone(),
            },
        );
        assert!(matches!(r, Reply::ActionAck { .. }), "i2:{nid} got {r:?}");
    }
    let v_both = view_dao(&mut host)?;
    let sum_free: u32 = v_both
        .side_trees
        .iter()
        .filter(|t| t.kind == "item")
        .map(|t| t.free_spent)
        .sum();
    assert_eq!(sum_free, NATAL_SIDE_TREE_FREE_ALLOWANCE);

    // Surviving shared rank on i1 cannot be respecced for 0 LT!
    let r_bypass = send_cmd(
        &mut host,
        Command::SideTreeUnallocate {
            tree_id: t1.clone(),
            node_id: "root".to_owned(),
            pay_with_pill: false,
        },
    );
    match r_bypass {
        Reply::Error { error } => assert_eq!(error.code, "insufficient_stones"),
        other => return Err(format!("expected insufficient_stones, got {other:?}")),
    }

    // Step B: Unequip + re-equip i2 clears free ranks without minting points.
    assert!(matches!(
        send_cmd(&mut host, Command::UnequipItem { slot: i2_s.clone() }),
        Reply::ActionAck { .. }
    ));
    let r_eq = send_cmd(
        &mut host,
        Command::EquipItem {
            item_id: i2_s.clone(),
            slot: None,
            replace_item_id: None,
        },
    );
    assert!(
        matches!(r_eq, Reply::ActionAck { .. }),
        "re-equip i2 got {r_eq:?}"
    );
    let v_un = view_dao(&mut host)?;
    assert_budget_conserved(&v_un);
    let d2_un = v_un
        .side_trees
        .iter()
        .find(|t| t.tree_id == t2)
        .ok_or_else(|| "missing t2 after unequip".to_owned())?;
    assert_eq!(d2_un.is_natal, Some(false));
    assert_eq!(d2_un.points_spent, 0);
    assert_eq!(d2_un.free_spent, 0);
    assert_eq!(v_un.budget.unspent, 0);

    // Step C: Purely-shared natal tree survives temporary unequip with 0 points lost.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.tree_points = Some(1);
    }
    assert!(matches!(
        send_cmd(
            &mut host,
            Command::SideTreeApply {
                tree_id: t2.clone(),
                node_id: i2_root,
            },
        ),
        Reply::ActionAck { .. }
    ));
    assert!(matches!(attune(&mut host, &i2_s), Reply::ActionAck { .. }));
    assert!(matches!(
        send_cmd(&mut host, Command::UnequipItem { slot: i2_s.clone() }),
        Reply::ActionAck { .. }
    ));
    let v_sh = view_dao(&mut host)?;
    let d2_sh = v_sh
        .side_trees
        .iter()
        .find(|t| t.tree_id == t2)
        .ok_or_else(|| "missing t2 shared".to_owned())?;
    assert_eq!(d2_sh.points_spent, 1);
    assert_eq!(d2_sh.free_spent, 0);
    assert_eq!(v_sh.budget.unspent, 0);

    // Step D: Out-of-band sever via real season step (`host.step()` -> `step_player_natal_nourishment`)
    // peels free ranks, keeps shared; permanent GodMode transfer_artifact refunds strictly shared (+1), never free (+2).
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.natal_item_id = Some(i1_s.clone());
        p.side_tree_ranks = Some(json!({
            t1.clone(): { "root": 1, "keen_1": 1, "crit_2": 1, "__free_spent__": 2 }
        }));
        p.tree_points = Some(0);
        p.extras.shift_remove("natal_attuned_this_season");
        if let Some(arr) = p.equipped.as_mut().and_then(|v| v.as_array_mut()) {
            arr.retain(|v| v.as_str() != Some(i1_s.as_str()));
        }
    }
    let _ = host.step();
    let p_sev = host
        .db()
        .people
        .get(pid)
        .ok_or_else(|| "missing player".to_owned())?;
    assert_eq!(p_sev.natal_item_id, None);
    assert_eq!(p_sev.tree_points, Some(0));
    let v_sev = view_dao(&mut host)?;
    let d1_sev = v_sev
        .side_trees
        .iter()
        .find(|t| t.tree_id == t1)
        .ok_or_else(|| "missing t1 after sever".to_owned())?;
    assert_eq!(d1_sev.free_spent, 0);
    assert_eq!(d1_sev.points_spent, 1);

    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.natal_item_id = Some(i1_s.clone());
        p.side_tree_ranks = Some(json!({
            t1.clone(): { "root": 1, "keen_1": 1, "crit_2": 1, "__free_spent__": 2 }
        }));
        p.tree_points = Some(0);
    }
    host.session_mut().pending_event = serde_json::Value::Null;
    let r_sb = send_cmd(&mut host, Command::EnableSandboxMode);
    assert!(
        matches!(r_sb, Reply::ActionAck { .. }),
        "sandbox got {r_sb:?}"
    );
    let r_xfer = send_cmd(
        &mut host,
        Command::GodModeOp {
            op: "transfer_artifact".to_owned(),
            target_id: Some(npc.to_string()),
            secondary_id: Some(i1_s),
            amount: None,
            text: None,
            flag: None,
            params: None,
        },
    );
    assert!(matches!(r_xfer, Reply::ActionAck { .. }), "got {r_xfer:?}");
    let p_xfer = host
        .db()
        .people
        .get(pid)
        .ok_or_else(|| "missing player".to_owned())?;
    assert_eq!(p_xfer.tree_points, Some(1));
    assert!(
        !view_dao(&mut host)?
            .side_trees
            .iter()
            .any(|t| t.tree_id == t1)
    );
    Ok(())
}

#[test]
fn t036_qi_refining_subtree_respec_quotes_zero_pills_and_preserves_inventory_pills() -> TestRes {
    let gd = shared_gd()?;
    let chain = find_hoa_chain(gd, 3)?;
    let (bridge, leaf) = (chain[1], chain[2]);
    let mut p = PersonRecord {
        realm_index: 0,
        level: 1,
        level_peak: 1,
        tree_nodes: chain,
        tree_points: Some(0),
        ..PersonRecord::default()
    };
    set_free_respec_tokens(&mut p, 1);
    let (mut host, pid) = make_host(gd, p, 0.0)?;
    let pill = ItemId::from_raw(77).ok_or_else(|| "i77".to_owned())?;
    host.db_mut().upsert_item(
        pill,
        ItemRecord {
            id: pill.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("pill".to_owned()),
            template_id: Some("tay_mach_dan".to_owned()),
            qty: Some(2.0),
            ..ItemRecord::default()
        },
    );

    for nid in [leaf, bridge] {
        let nd = view_node(&mut host, nid)?;
        assert_eq!(nd.unallocate_cost_lt, 0);
        assert_eq!(nd.subtree_respec_cost_lt, 0);
        assert_eq!(nd.subtree_respec_pills, 0);
        assert_eq!(nd.respec_pills, 2);
    }
    let r = send_cmd(
        &mut host,
        Command::DaoRespecSubtree {
            root_node_id: bridge,
            pay_with_pill: true,
        },
    );
    assert!(matches!(r, Reply::ActionAck { .. }), "got {r:?}");
    let v = view_dao(&mut host)?;
    assert_eq!(v.budget.unspent, 2);
    assert_eq!(v.respec_pills, Some(2));
    assert_eq!(v.free_respec_tokens, Some(1));
    Ok(())
}

#[test]
fn t036_clamping_dedup_partial_way_subsidy_and_attempt_breakthrough_token() -> TestRes {
    let gd = shared_gd()?;
    let way_cat = DaoWayCatalog::from_game_data(gd).map_err(|e| e.to_string())?;
    let (start, first, _) = two_way_path_nodes(&way_cat, "kim")?;
    let (mut host, pid) = make_host(
        gd,
        PersonRecord {
            realm_index: 1,
            level: 11,
            level_peak: 11,
            tree_points: Some(0),
            ways_unlocked: Some(json!(["kim"])),
            way_nodes_open: Some(json!({ "kim": [start, first, first] })),
            side_tree_ranks: Some(json!({ "tech:main": { "root": 1, "__free_spent__": 2 } })),
            extras: {
                let mut e = sim_core::OrdMap::new();
                e.insert(
                    sim_rules::dao::WAY_INSIGHT_SUBSIDY_KEY.to_owned(),
                    json!({ "kim": { "available": 2, "spent": 2 } }),
                );
                e
            },
            ..PersonRecord::default()
        },
        0.0,
    )?;

    // RC-W5AR3-03 & RC-W5AR3-04: duplicate way node IDs deduplicated & free_available clamped >= free_spent.
    let v = view_dao(&mut host)?;
    assert_budget_conserved(&v);
    assert_eq!(v.budget.way, 0);
    let wsum = v
        .unlocked_ways
        .iter()
        .find(|w| w.way_id == "kim")
        .ok_or_else(|| "missing kim".to_owned())?;
    assert_eq!(wsum.free_spent, Some(2));
    assert_eq!(wsum.free_remaining, Some(0));
    assert_eq!(v.way_insight_subsidy_remaining, Some(0));
    if let Some(st) = v.side_trees.iter().find(|t| t.tree_id == "tech:main") {
        assert!(st.free_available >= st.free_spent);
        assert_eq!(st.free_remaining, 0);
        assert_eq!(st.respec_cost_lt, Some(120));
    }

    // RC-W5AR3-04: cleared way_nodes_open keeps aggregate equal to sum of per-Way free_remaining.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.way_nodes_open = Some(json!({ "kim": [start] }));
    }
    let v_clr = view_dao(&mut host)?;
    let sum_rem: u32 = v_clr
        .unlocked_ways
        .iter()
        .filter_map(|w| w.free_remaining)
        .sum();
    assert_eq!(v_clr.way_insight_subsidy_remaining, Some(sum_rem));
    assert_eq!(sum_rem, 2);

    // End-to-end Command::AttemptBreakthrough grants +1 token on realm advance.
    let bar = sim_rules::cultivation::ladder::bar_cost(gd, 0);
    let pill_id = ItemId::from_raw(55).ok_or_else(|| "i55".to_owned())?;
    let req_tag = gd
        .realms
        .iter()
        .nth(1)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
        .and_then(|er| er.get("item_tag"))
        .and_then(sim_data::DataVal::as_str)
        .ok_or_else(|| "missing realm 1 pill tag".to_owned())?;
    let mut got_token = false;
    for seed in 1_u64..=30 {
        let (mut h, bt_pid) = make_host_seeded(
            seed,
            gd,
            PersonRecord {
                realm_index: 0,
                stage: 3,
                level: 10,
                level_peak: 10,
                tu_vi: bar + 10.0,
                vitality: 1.0,
                ..PersonRecord::default()
            },
            0.0,
        )?;
        h.db_mut().upsert_item(
            pill_id,
            ItemRecord {
                id: pill_id.to_string(),
                owner_id: Some(bt_pid.to_string()),
                kind: Some("pill".to_owned()),
                template_id: Some(req_tag.to_owned()),
                quality: Some(json!(4)),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
        h.session_mut().tribulation_enabled = false;
        let rep = send_cmd(
            &mut h,
            Command::AttemptBreakthrough {
                pill_item_id: Some(pill_id.to_string()),
                use_talisman: false,
                burn_life: Some(false),
                confirm_bare: Some(true),
            },
        );
        if let Some(p) = h.db().people.get(bt_pid) {
            if p.realm_index == 1 {
                assert!(matches!(rep, Reply::ActionAck { .. }));
                assert_eq!(free_respec_tokens(p), 1);
                got_token = true;
                break;
            }
            assert_eq!(free_respec_tokens(p), 0);
        }
    }
    assert!(got_token, "expected at least 1 winning breakthrough seed");
    Ok(())
}
