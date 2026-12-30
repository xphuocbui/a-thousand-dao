//! Integration tests for `sim-rules::dao` (Wave 2 Lane 2B) backed by real `assets/data/`.

use std::path::PathBuf;
use std::sync::OnceLock;

use sim_core::{GodotPcg32, OrdMap};
use sim_data::{FsAssetSource, GameData};
use sim_rules::dao::allocator::{
    self, AllocProfile, AllocatorConfig, AllocatorInput, allocate_npc, allocate_npc_masteries,
};
use sim_rules::dao::allocator_tables::{
    KS_NEVER_GREEDY_SET, PROF_ACTIVE, PROF_HAS_BUILD_ARTS, PROF_LIMIT_ONE_KEYSTONE, TAG_FIRE,
};
use sim_rules::dao::mastery::{self, MasteryAllocState, MasteryIndex, VALID_GROUPS};
use sim_rules::dao::side_tree::{self, ItemEntryView, LoadoutView, META_FREE_SPENT, TechEntryView};
use sim_rules::dao::tree::{
    AllocateRequest, DaoDoBitset, DaoDoGraph, NodeKind, RespecRequest, V5_CAP_COUNT, V5_EDGE_COUNT,
    V5_EFFECT_COUNT, V5_GRANT_COUNT, V5_MAP_SHA256, V5_NODE_COUNT, respec_unit_cost_lt,
    subtree_respec_cost_lt, subtree_respec_pill_cost,
};
use sim_rules::dao::way::{
    self, BuildSignals, CANONICAL_WAY_EDGE_COUNT, CANONICAL_WAY_NODE_COUNT, DaoWayCatalog,
    WayCharState,
};
use sim_rules::dao::{
    CAP_CONCEALED_BREATH, DaoPointBudget, EFFECT_SUN_NEVER_SETS, RESPEC_PILL_ID, RootState,
    VariantMeta, accepts_respec_pill, base_effect_name,
};

fn game_data() -> Result<&'static GameData, &'static str> {
    static GD: OnceLock<Result<GameData, String>> = OnceLock::new();
    match GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let source = FsAssetSource::new(dir, None);
        GameData::load(&source).map_err(|e| e.to_string())
    }) {
        Ok(gd) => Ok(gd),
        Err(msg) => Err(msg.as_str()),
    }
}

fn fire_root() -> RootState {
    let mut elements = OrdMap::new();
    elements.insert("hoa".to_owned(), 70.0);
    elements.insert("moc".to_owned(), 40.0);
    RootState {
        elements,
        variants: OrdMap::new(),
        road: OrdMap::new(),
    }
}

#[test]
fn loads_canonical_v5_dao_do_and_301_way_graphs() {
    let gd = game_data().expect("load assets/data");
    let graph = DaoDoGraph::from_game_data(gd).expect("DaoDoGraph v5 anchors valid");
    assert_eq!(graph.baseline, "v5");
    assert_eq!(graph.map_sha256, V5_MAP_SHA256);
    assert_eq!(graph.nodes.len(), V5_NODE_COUNT);
    assert_eq!(graph.edge_count, V5_EDGE_COUNT);
    assert_eq!(graph.effect_node_count, V5_EFFECT_COUNT);
    assert_eq!(graph.cap_node_count, V5_CAP_COUNT);
    assert_eq!(graph.grant_node_count, V5_GRANT_COUNT);
    assert_eq!(
        graph.nodes.iter().filter(|n| n.closes.is_some()).count(),
        58
    );

    let bs = DaoDoBitset::from_raw_ids(&graph, &[0, 36, 9031]);
    assert_eq!(std::mem::size_of::<DaoDoBitset>(), 127 * 8);
    assert_eq!(bs.count(), 3);
    assert_eq!(bs.to_raw_ids(&graph), vec![0, 36, 9031]);

    let way_cat = DaoWayCatalog::from_game_data(gd).expect("DaoWayCatalog 301-Way anchors valid");
    assert_eq!(way_cat.ways.len(), 301);
    assert_eq!(way_cat.total_nodes, CANONICAL_WAY_NODE_COUNT);
    assert_eq!(way_cat.total_edges, CANONICAL_WAY_EDGE_COUNT);

    let phan_than = way_cat.way("phan_than").expect("phan_than exists");
    assert!(
        phan_than
            .node_effects
            .iter()
            .any(|e| e.as_deref() == Some("The Avatar Walks"))
    );
    let ky_go = way_cat.way("ky_go").expect("ky_go exists");
    assert!(
        ky_go
            .node_effects
            .iter()
            .any(|e| e.as_deref() == Some("Every Move Was Planned"))
    );
    let hon_don = way_cat.way("hon_don").expect("hon_don exists");
    assert!(
        hon_don
            .node_effects
            .iter()
            .any(|e| e.as_deref() == Some("Innate Understanding"))
    );
}

#[test]
fn concave_respec_knee_curve_and_pill_rules() {
    let gd = game_data().expect("load assets/data");
    assert!(accepts_respec_pill(RESPEC_PILL_ID));
    assert!(accepts_respec_pill("tay_mach_dan"));
    assert!(!accepts_respec_pill("tay_tuy_dan"));

    // Linear up to knee (10) at Core Formation (realm 2, unit 800 LT).
    let unit = respec_unit_cost_lt(2, Some(gd));
    assert_eq!(unit, 800);
    assert_eq!(subtree_respec_cost_lt(2, 0, Some(gd)), 0);
    assert_eq!(subtree_respec_cost_lt(2, 10, Some(gd)), 10 * unit);

    // Strictly increasing concave curve past knee 10 (bulk discount per marginal node).
    let c11 = subtree_respec_cost_lt(2, 11, Some(gd));
    let c20 = subtree_respec_cost_lt(2, 20, Some(gd));
    let c40 = subtree_respec_cost_lt(2, 40, Some(gd));
    assert!(c11 > 10 * unit);
    assert!(c11 < 11 * unit);
    assert!(c20 > c11);
    assert!(c40 > c20);
    assert!(c40 < 40 * unit);
    // Diminishing marginal increase: (c20 - c10) > (c40 - c30).
    let c30 = subtree_respec_cost_lt(2, 30, Some(gd));
    assert!((c20 - 10 * unit) > (c40 - c30));

    // Pill cost knee at 12.
    assert_eq!(subtree_respec_pill_cost(0, Some(gd)), 0);
    assert_eq!(subtree_respec_pill_cost(4, Some(gd)), 1);
    assert_eq!(subtree_respec_pill_cost(8, Some(gd)), 2);
    assert_eq!(subtree_respec_pill_cost(12, Some(gd)), 3);
    assert!(subtree_respec_pill_cost(30, Some(gd)) >= 4);
}

#[test]
fn bfs_connectivity_closes_and_would_orphan_mastery_guard() {
    let gd = game_data().expect("load assets/data");
    let graph = DaoDoGraph::from_game_data(gd).expect("load v5 graph");
    let mastery_idx = MasteryIndex::build(&graph, &gd.dao_do_masteries);

    // Live mastery metadata check: 19 groups, 863 non-keystone clusters, npc_use=true.
    assert_eq!(gd.dao_do_masteries.groups.len(), 19);
    assert!(mastery::npc_use(gd));
    assert!(mastery::allow_reallocate(gd));
    assert_eq!(mastery_idx.non_keystone_clusters.len(), 863);
    assert_eq!(mastery_idx.keystone_clusters.len(), 58);
    assert_eq!(mastery::npc_points_total(0, gd), 0);
    assert_eq!(mastery::npc_points_total(1, gd), 0);
    assert_eq!(mastery::npc_points_total(2, gd), 1);
    assert_eq!(mastery::npc_points_total(3, gd), 2);
    assert_eq!(mastery::npc_points_total(4, gd), 3);
    for g in VALID_GROUPS {
        assert!(gd.dao_do_masteries.groups.contains_key(&g.to_owned()));
    }

    // Build a connected path from fire start (36) to the nearest notable with a valid cluster.
    let start_id = *graph.starts.get(&"hoa".to_owned()).expect("hoa start");
    let root = fire_root();
    let target_notable = graph
        .nodes
        .iter()
        .filter(|n| n.kind == NodeKind::Notable && n.cluster.is_some())
        .map(|n| (n.raw_id, graph.path_to(&[start_id], &root, 3, gd, n.raw_id)))
        .filter(|(_, p)| p.len() >= 2)
        .min_by_key(|(nid, p)| (p.len(), *nid))
        .expect("reachable notable from hoa start");
    let notable_id = target_notable.0;
    let path = target_notable.1;
    let cluster_id = graph
        .node(notable_id)
        .and_then(|n| n.cluster)
        .expect("cluster");
    let group_id = mastery_idx.cluster_group(cluster_id).expect("valid group");
    let opt_id = mastery_idx
        .option_ids_by_group
        .get(&group_id.to_owned())
        .and_then(|v| v.first())
        .expect("group has option")
        .clone();

    let mut open_ids = vec![start_id];
    for &nid in &path {
        let req = AllocateRequest {
            open_ids: &open_ids,
            tree_points: 10,
            realm_index: 3,
            held_caps: &[],
            root: &root,
            node_id: nid,
        };
        let plan = graph.plan_allocate(&req, gd);
        assert!(plan.ok, "expected {nid} allocatable: {}", plan.reason);
        open_ids.push(nid);
    }

    // Verify mastery unlocks and allocates cleanly.
    assert!(mastery_idx.is_cluster_unlocked(&graph, &open_ids, cluster_id));
    let mut active_masteries = OrdMap::new();
    let m_state = MasteryAllocState {
        open_ids: &open_ids,
        active_masteries: &active_masteries,
        points_total: mastery::points_total(3, 0, gd),
    };
    assert!(
        mastery_idx
            .can_allocate(&graph, &m_state, gd, cluster_id, &opt_id)
            .is_ok()
    );
    active_masteries.insert(cluster_id, opt_id);

    // Pruning the start node is always refused.
    let start_respec = graph.preview_respec_subtree(&RespecRequest {
        open_ids: &open_ids,
        active_masteries: &active_masteries,
        realm_index: 3,
        root_node_id: start_id,
        gd: Some(gd),
        unallocate_orphaned_masteries: false,
        mastery_idx: Some(&mastery_idx),
    });
    assert!(!start_respec.ok);
    assert_eq!(start_respec.reason_code, "root_node");

    // Pruning the bridge node with unallocate_orphaned_masteries=false triggers would_orphan_mastery.
    let bridge_id = path[0];
    let blocked = graph.preview_respec_subtree(&RespecRequest {
        open_ids: &open_ids,
        active_masteries: &active_masteries,
        realm_index: 3,
        root_node_id: bridge_id,
        gd: Some(gd),
        unallocate_orphaned_masteries: false,
        mastery_idx: Some(&mastery_idx),
    });
    assert!(!blocked.ok);
    assert_eq!(blocked.reason_code, "would_orphan_mastery");
    assert_eq!(blocked.orphaned_mastery_clusters, vec![cluster_id]);
    assert!(blocked.nodes_to_remove.contains(&notable_id));

    // With unallocate_orphaned_masteries=true, mastery reallocation fee is added on top of node cost.
    let allowed = graph.preview_respec_subtree(&RespecRequest {
        open_ids: &open_ids,
        active_masteries: &active_masteries,
        realm_index: 3,
        root_node_id: bridge_id,
        gd: Some(gd),
        unallocate_orphaned_masteries: true,
        mastery_idx: Some(&mastery_idx),
    });
    assert!(allowed.ok);
    assert_eq!(allowed.mastery_cost_lt, mastery::reallocate_cost_lt(3, gd));
    assert_eq!(
        allowed.cost_lt,
        allowed.node_cost_lt + allowed.mastery_cost_lt
    );

    // Check closes metadata & Sun That Never Sets capability suppression.
    let sun_node = graph
        .nodes
        .iter()
        .find(|n| {
            n.effect
                .as_deref()
                .is_some_and(|e| base_effect_name(e) == EFFECT_SUN_NEVER_SETS)
        })
        .expect("Sun That Never Sets node exists");
    assert!(sun_node.closes.is_some());
    assert!(
        graph.is_capability_suppressed(CAP_CONCEALED_BREATH, &[EFFECT_SUN_NEVER_SETS.to_owned()])
    );
}

#[test]
fn side_tree_free_spent_active_gate_and_idempotent_refund() {
    let gd = game_data().expect("load assets/data");
    assert_eq!(gd.dao_do_side_trees.templates.len(), 10);

    let techs = vec![TechEntryView {
        key: "main_hoa".to_owned(),
        tech_id: "main_hoa".to_owned(),
        tech_kind: "main".to_owned(),
        name: "Flame Manual".to_owned(),
        layer: 6,
        names: vec!["hoa".to_owned()],
        side_tree_template: None,
    }];
    let items = vec![
        ItemEntryView {
            id: "it_sword".to_owned(),
            name: "Azure Blade".to_owned(),
            kind: "artifact".to_owned(),
            named: None,
            base: "phi_kiem".to_owned(),
            family: String::new(),
            grade: 3,
            side_tree_template: None,
            destroyed: false,
            owner_id: "p1".to_owned(),
            consigned: false,
            consignor_id: None,
        },
        ItemEntryView {
            id: "it_overflow".to_owned(),
            name: "Spare Shield".to_owned(),
            kind: "artifact".to_owned(),
            named: None,
            base: "thuan".to_owned(),
            family: String::new(),
            grade: 3,
            side_tree_template: None,
            destroyed: false,
            owner_id: "p1".to_owned(),
            consigned: false,
            consignor_id: None,
        },
    ];
    let mut all_ranks: OrdMap<String, OrdMap<String, u32>> = OrdMap::new();
    let mut tree_points = 10_u32;

    let pick_steps = |tmpl: &sim_data::SideTreeTemplateDef, count: usize| -> Vec<String> {
        let mut ranks: OrdMap<String, u32> = OrdMap::new();
        let mut steps = Vec::new();
        while steps.len() < count {
            let Some(nd) = tmpl.nodes.iter().find(|n| {
                let cur = ranks.get(&n.id).copied().unwrap_or(0);
                cur < n.max_rank.max(1)
                    && (n.parents.is_empty()
                        || n.parents
                            .iter()
                            .any(|p| ranks.get(p).copied().unwrap_or(0) >= 1))
            }) else {
                break;
            };
            let cur = ranks.get(&nd.id).copied().unwrap_or(0);
            ranks.insert(nd.id.clone(), cur + 1);
            steps.push(nd.id.clone());
        }
        assert_eq!(steps.len(), count, "template {} had too few ranks", tmpl.id);
        steps
    };

    // Layer 6 tech grants 2 free mastery points tracked under __free_spent__.
    let tech_tid = "tech:main_hoa";
    assert_eq!(side_tree::free_allowance_for_tree(gd, &techs, tech_tid), 2);
    let tech_tmpl = gd
        .dao_do_side_trees
        .templates
        .get(&"tech_hoa".to_owned())
        .expect("tech_hoa template");
    let tech_steps = pick_steps(tech_tmpl, 3);
    let alloc_tech = side_tree::plan_allocate(
        gd,
        &techs,
        &items,
        &all_ranks,
        tree_points,
        tech_tid,
        &tech_steps,
    )
    .expect("allocate 3 tech steps (2 free + 1 shared)");
    assert_eq!(alloc_tech.free_used, 2);
    assert_eq!(alloc_tech.shared_cost, 1);
    assert_eq!(
        alloc_tech
            .final_ranks
            .get(&META_FREE_SPENT.to_owned())
            .copied(),
        Some(2)
    );
    assert_eq!(side_tree::points_spent_in(&alloc_tech.final_ranks), 3);
    assert_eq!(
        side_tree::shared_points_spent_in(&alloc_tech.final_ranks),
        1
    );
    all_ranks.insert(tech_tid.to_owned(), alloc_tech.final_ranks);
    tree_points -= alloc_tech.shared_cost;

    // Allocate 2 shared points into equipped controlled sword + 1 into overflow shield.
    let blade_tmpl = gd
        .dao_do_side_trees
        .templates
        .get(&"item_blade".to_owned())
        .expect("item_blade template");
    let blade_steps = pick_steps(blade_tmpl, 2);
    let alloc_item = side_tree::plan_allocate(
        gd,
        &techs,
        &items,
        &all_ranks,
        tree_points,
        "item:it_sword",
        &blade_steps,
    )
    .expect("allocate 2 item blade ranks");
    assert_eq!(alloc_item.free_used, 0);
    assert_eq!(alloc_item.shared_cost, 2);
    all_ranks.insert("item:it_sword".to_owned(), alloc_item.final_ranks);
    tree_points -= alloc_item.shared_cost;

    let def_tmpl = gd
        .dao_do_side_trees
        .templates
        .get(&"item_defence".to_owned())
        .expect("item_defence template");
    let def_steps = pick_steps(def_tmpl, 1);
    let alloc_over = side_tree::plan_allocate(
        gd,
        &techs,
        &items,
        &all_ranks,
        tree_points,
        "item:it_overflow",
        &def_steps,
    )
    .expect("allocate overflow shield rank");
    all_ranks.insert("item:it_overflow".to_owned(), alloc_over.final_ranks);
    tree_points -= alloc_over.shared_cost;

    // Active loadout gating: slotted tech + controlled sword active; overflow shield dormant!
    let slotted = vec!["main_hoa".to_owned()];
    let equipped = vec!["it_sword".to_owned(), "it_overflow".to_owned()];
    let controlled = vec!["it_sword".to_owned()];
    let loadout = LoadoutView {
        owner_id: "p1",
        techs: &techs,
        items: &items,
        slotted_cong_phap: &slotted,
        equipped_ids: &equipped,
        controlled_items: &controlled,
        all_ranks: &all_ranks,
    };
    let descs = side_tree::trees_for(gd, &loadout);
    assert!(
        descs
            .iter()
            .find(|d| d.tree_id == tech_tid)
            .expect("tech")
            .active
    );
    assert!(
        descs
            .iter()
            .find(|d| d.tree_id == "item:it_sword")
            .expect("sword")
            .active
    );
    assert!(
        !descs
            .iter()
            .find(|d| d.tree_id == "item:it_overflow")
            .expect("overflow")
            .active
    );
    let mods = side_tree::collect_mods(gd, &loadout);
    assert!(mods.iter().all(|m| !m.source.contains("Spare Shield")));

    // Idempotent refund_item_tree on permanent loss: refunds once, second call yields 0.
    let before = tree_points;
    let r1 = side_tree::refund_item_tree(&mut all_ranks, &mut tree_points, "it_sword");
    assert!(r1.removed);
    assert_eq!(r1.refunded_points, 2);
    assert_eq!(tree_points, before + 2);
    let r2 = side_tree::refund_item_tree(&mut all_ranks, &mut tree_points, "it_sword");
    assert!(!r2.removed);
    assert_eq!(r2.refunded_points, 0);
    assert_eq!(tree_points, before + 2);
}

#[test]
fn shared_pool_conservation_and_301_way_glimpses_and_respec() {
    let gd = game_data().expect("load assets/data");
    let way_cat = DaoWayCatalog::from_game_data(gd).expect("301-way catalog");

    let mut state = WayCharState {
        id: "player_1".to_owned(),
        realm_index: 2,
        sect_key: "lac_ha".to_owned(),
        ways_unlocked: vec!["phan_than".to_owned()],
        way_nodes_open: OrdMap::new(),
        way_glimpses_used: OrdMap::new(),
        avatar_way_id: None,
        tree_points: 40,
        root: fire_root(),
    };
    let phan_than = way_cat.way("phan_than").expect("phan_than");
    let avatar_nid = phan_than
        .node_effects
        .iter()
        .position(|e| e.as_deref() == Some("The Avatar Walks"))
        .expect("avatar capstone") as u32;
    let path = way_cat.shortest_path("phan_than", phan_than.start_id, avatar_nid);
    assert!(path.len() >= 2);
    let to_buy = &path[1..];
    let alloc = way::can_open(&way_cat, &state, gd, "phan_than", to_buy).expect("can open path");
    assert_eq!(alloc.point_cost, (to_buy.len() as u32) * way::node_cost(gd));
    state.tree_points -= alloc.point_cost;
    state
        .way_nodes_open
        .insert("phan_than".to_owned(), path.clone());

    assert!(way::has_avatar_fifth_dao(&way_cat, &state));
    assert_eq!(way::max_ways(&way_cat, &state), 5);
    assert_eq!(way::way_stat_scale(&state, "phan_than"), 1.0);

    // Every Move Was Planned & Innate Understanding hooks.
    let ky_go = way_cat.way("ky_go").expect("ky_go");
    let two_g_nid = ky_go
        .node_effects
        .iter()
        .position(|e| e.as_deref() == Some("Every Move Was Planned"))
        .expect("ky_go capstone") as u32;
    state
        .way_nodes_open
        .insert("ky_go".to_owned(), vec![ky_go.start_id, two_g_nid]);
    assert_eq!(way::max_guards_per_art(&way_cat, &state), 2);

    // Shared pool conservation invariant.
    let open_dao_marks = 12_u32;
    let side_tree_shared = 3_u32;
    let way_spent = way::points_spent_total(&way_cat, &state, gd);
    let budget = DaoPointBudget::compute(
        open_dao_marks,
        side_tree_shared,
        way_spent,
        state.tree_points,
    );
    assert!(budget.is_conserved());
    assert_eq!(
        budget.unspent,
        budget.points_total
            - budget.open_dao_marks
            - budget.side_tree_points_spent
            - budget.way_points_spent
    );

    // Deterministic glimpse offers (1 Sect Signature + 2 Build Affinity slots).
    let mut signals = BuildSignals::default();
    signals.tags.insert("hoa".to_owned(), 3.0);
    signals.scopes.insert("fire".to_owned(), 2.5);
    signals.categories.insert("element".to_owned(), 2.0);
    let offers_a = way::glimpse_offers(&way_cat, &state, &signals, gd, "seed_42", 0, "");
    let offers_b = way::glimpse_offers(&way_cat, &state, &signals, gd, "seed_42", 0, "");
    assert_eq!(offers_a, offers_b);
    assert_eq!(offers_a.len(), gd.dao_constants.dao_offer_size as usize);

    // Respec multiplier = 2x Dao Do unit cost.
    assert_eq!(way::way_respec_mult(gd), 2);
    assert_eq!(
        way::respec_cost_lt(2, gd),
        respec_unit_cost_lt(2, Some(gd)) * 2
    );
    let leaf = *to_buy.last().expect("leaf node");
    let rp = way::preview_respec(&way_cat, &state, gd, "phan_than", leaf).expect("can respec leaf");
    assert_eq!(rp.refunded_points, way::node_cost(gd));
    assert_eq!(rp.cost_lt, respec_unit_cost_lt(2, Some(gd)) * 2);

    // Binding 5th Way scales stats by 0.5 and locks unallocating The Avatar Walks.
    state.avatar_way_id = Some("ky_go".to_owned());
    assert_eq!(way::way_stat_scale(&state, "ky_go"), 0.5);
    let lock_err = way::preview_respec(&way_cat, &state, gd, "phan_than", avatar_nid)
        .expect_err("cannot unallocate Avatar Walks after binding 5th Way");
    assert_eq!(lock_err.0, "avatar_fifth_way_bound");
}

#[test]
fn deterministic_op_capped_npc_allocator_never_picks_forbidden_keystones() {
    let gd = game_data().expect("load assets/data");
    let graph = DaoDoGraph::from_game_data(gd).expect("load v5 graph");
    let mastery_idx = MasteryIndex::build(&graph, &gd.dao_do_masteries);
    let cfg = AllocatorConfig::from_game_data(gd);
    let root = fire_root();
    let meta = VariantMeta::from_game_data(gd);
    let start_id = graph.npc_start(&root, &meta).expect("npc start");

    let profile = AllocProfile {
        flags: PROF_ACTIVE | PROF_LIMIT_ONE_KEYSTONE | PROF_HAS_BUILD_ARTS,
        active_tags: TAG_FIRE,
        dmg_tags: TAG_FIRE,
        art_els: TAG_FIRE,
        art_entries: Vec::new(),
    };
    let input = AllocatorInput {
        initial_open: vec![start_id],
        tree_points: 180,
        realm_index: 3,
        initial_caps: Vec::new(),
        root,
        focus: vec!["hoa".to_owned()],
        profile,
        op_cap_override: Some(120),
    };

    let mut rng_a = GodotPcg32::from_seed(99_123);
    let mut rng_b = GodotPcg32::from_seed(99_123);
    let plan_a = allocate_npc(&graph, &cfg, &input, &mut rng_a);
    let plan_b = allocate_npc(&graph, &cfg, &input, &mut rng_b);

    // 100% bit-identical across runs + op-cap respected strictly.
    assert_eq!(plan_a, plan_b);
    assert_eq!(plan_a.pops, 120);
    assert!(plan_a.op_cap_exceeded);
    assert_eq!(plan_a.opened.len(), 120);

    // Zero KS_NEVER_GREEDY_SET picks ever selected by greedy allocator.
    for &nid in &plan_a.opened {
        let nd = graph.node(nid).expect("node exists");
        if nd.kind == NodeKind::Keystone {
            let short = base_effect_name(nd.effect.as_deref().unwrap_or(&nd.name));
            assert!(
                !KS_NEVER_GREEDY_SET.contains(&short),
                "allocator picked forbidden greedy keystone '{short}'"
            );
        }
    }

    // Check road purity write-back if any road node with grants was touched.
    let touched_grant = plan_a
        .opened
        .iter()
        .any(|&nid| graph.node(nid).is_some_and(|n| !n.grants.is_empty()));
    if touched_grant {
        assert!(!plan_a.road_final.is_empty());
        assert_eq!(plan_a.road_final.len(), plan_a.road_grants.len());
    }

    // Check NPC mastery allocation honors live npc_use=true and npc_budget_by_realm[3]=2.
    let mut full_open = vec![start_id];
    full_open.extend(&plan_a.opened);
    let mut m_rng_a = GodotPcg32::from_seed(777);
    let mut m_rng_b = GodotPcg32::from_seed(777);
    let m_a = allocate_npc_masteries(&graph, &mastery_idx, gd, &full_open, 3, &mut m_rng_a);
    let m_b = allocate_npc_masteries(&graph, &mastery_idx, gd, &full_open, 3, &mut m_rng_b);
    assert_eq!(m_a, m_b);
    assert!(m_a.len() <= mastery::npc_points_total(3, gd) as usize);
    assert!(!m_a.is_empty());
    assert_eq!(allocator::DEFAULT_ALLOC_MAX_POPS, 2_000);
}

#[test]
fn t036_revoke_natal_subsidy_peels_free_leaves_preserves_shared_and_never_mints() {
    let gd = game_data().expect("load assets/data");
    let tmpl = gd
        .dao_do_side_trees
        .templates
        .get(&"item_blade".to_owned())
        .expect("item_blade template");
    let meta_key = META_FREE_SPENT.to_owned();
    let tid = "item:i1".to_owned();

    // 1. Purely shared: untouched, mutated == false, tp == 0.
    let mut r1: OrdMap<String, OrdMap<String, u32>> = OrdMap::new();
    let mut inner1 = OrdMap::new();
    inner1.insert("root".to_owned(), 1);
    inner1.insert("keen_1".to_owned(), 2);
    r1.insert(tid.clone(), inner1.clone());
    let mut tp1 = 0_u32;
    let res1 = sim_rules::dao::revoke_natal_side_tree_subsidy(&mut r1, &mut tp1, "i1", Some(tmpl));
    assert!(!res1.mutated);
    assert_eq!(res1.preserved_shared_ranks, 3);
    assert_eq!(r1.get(&tid), Some(&inner1));
    assert_eq!(tp1, 0);

    // 2. Purely free: erased completely, tp == 0.
    let mut r2: OrdMap<String, OrdMap<String, u32>> = OrdMap::new();
    let mut inner2 = OrdMap::new();
    inner2.insert("root".to_owned(), 1);
    inner2.insert("keen_1".to_owned(), 1);
    inner2.insert(meta_key.clone(), 2);
    r2.insert(tid.clone(), inner2);
    let mut tp2 = 0_u32;
    let res2 = sim_rules::dao::revoke_natal_side_tree_subsidy(&mut r2, &mut tp2, "i1", Some(tmpl));
    assert!(res2.mutated);
    assert_eq!(res2.revoked_free_ranks, 2);
    assert!(!r2.contains_key(&tid));
    assert_eq!(tp2, 0);

    // 3. Mixed multi-rank: peels crit_2 (depth 2) then keen_1 (3 -> 2), preserves 3 shared ranks, tp == 0.
    let mut r3: OrdMap<String, OrdMap<String, u32>> = OrdMap::new();
    let mut inner3 = OrdMap::new();
    inner3.insert("root".to_owned(), 1);
    inner3.insert("keen_1".to_owned(), 3);
    inner3.insert("crit_2".to_owned(), 1);
    inner3.insert(meta_key.clone(), 2);
    r3.insert(tid.clone(), inner3);
    let mut tp3 = 0_u32;
    let res3 = sim_rules::dao::revoke_natal_side_tree_subsidy(&mut r3, &mut tp3, "i1", Some(tmpl));
    assert!(res3.mutated);
    assert_eq!(res3.revoked_free_ranks, 2);
    assert_eq!(res3.preserved_shared_ranks, 3);
    assert_eq!(res3.fallback_refunded_shared, 0);
    assert_eq!(tp3, 0);
    let after3 = r3.get(&tid).expect("shared tree preserved");
    assert_eq!(after3.get(&meta_key), None);
    assert_eq!(after3.get(&"root".to_owned()).copied(), Some(1));
    assert_eq!(after3.get(&"keen_1".to_owned()).copied(), Some(2));
    assert_eq!(after3.get(&"crit_2".to_owned()), None);
    assert_eq!(side_tree::free_spent_in(after3), 0);
    assert_eq!(side_tree::points_spent_in(after3), 3);
    assert_eq!(side_tree::shared_points_spent_in(after3), 3);
    // Calling a second time is a strict no-op.
    let res3b = sim_rules::dao::revoke_natal_side_tree_subsidy(&mut r3, &mut tp3, "i1", Some(tmpl));
    assert!(!res3b.mutated);
    assert_eq!(tp3, 0);

    // 4. Mixed diamond DAG: peels res_2 (depth 2) then sense_1 (depth 1, lex > keen_1).
    let mut r4: OrdMap<String, OrdMap<String, u32>> = OrdMap::new();
    let mut inner4 = OrdMap::new();
    inner4.insert("root".to_owned(), 1);
    inner4.insert("keen_1".to_owned(), 1);
    inner4.insert("sense_1".to_owned(), 1);
    inner4.insert("res_2".to_owned(), 1);
    inner4.insert(meta_key.clone(), 2);
    r4.insert(tid.clone(), inner4);
    let mut tp4 = 0_u32;
    let res4 = sim_rules::dao::revoke_natal_side_tree_subsidy(&mut r4, &mut tp4, "i1", Some(tmpl));
    assert!(res4.mutated);
    assert_eq!(res4.revoked_free_ranks, 2);
    assert_eq!(res4.preserved_shared_ranks, 2);
    assert_eq!(tp4, 0);
    let after4 = r4.get(&tid).expect("diamond shared preserved");
    assert_eq!(after4.get(&"root".to_owned()).copied(), Some(1));
    assert_eq!(after4.get(&"keen_1".to_owned()).copied(), Some(1));
    assert_eq!(after4.get(&"sense_1".to_owned()), None);
    assert_eq!(after4.get(&"res_2".to_owned()), None);
    assert_eq!(side_tree::free_spent_in(after4), 0);
    assert_eq!(side_tree::shared_points_spent_in(after4), 2);

    // 5. No-template fallback: removes tree and refunds strictly shared (1), never free (2).
    let mut r5: OrdMap<String, OrdMap<String, u32>> = OrdMap::new();
    let mut inner5 = OrdMap::new();
    inner5.insert("root".to_owned(), 1);
    inner5.insert("keen_1".to_owned(), 1);
    inner5.insert("crit_2".to_owned(), 1);
    inner5.insert(meta_key, 2);
    r5.insert(tid.clone(), inner5);
    let mut tp5 = 0_u32;
    let res5 = sim_rules::dao::revoke_natal_side_tree_subsidy(&mut r5, &mut tp5, "i1", None);
    assert!(res5.mutated);
    assert_eq!(res5.revoked_free_ranks, 2);
    assert_eq!(res5.fallback_refunded_shared, 1);
    assert!(!r5.contains_key(&tid));
    assert_eq!(tp5, 1);
}

#[test]
fn t036_preview_respec_subtree_realm_0_zero_pill_cost() {
    let gd = game_data().expect("load assets/data");
    let graph = DaoDoGraph::from_game_data(gd).expect("load v5 graph");
    let start_id = *gd.dao_do_map.starts.get(&"hoa".to_owned()).expect("hoa");
    // DFS simple path of 6 nodes from hoa start so pruning open[1] removes all 5 nodes.
    let mut stack = vec![(start_id, vec![start_id])];
    let mut open = vec![start_id];
    while let Some((cur, path)) = stack.pop() {
        if path.len() >= 6 {
            open = path;
            break;
        }
        if let Some(ix) = graph.to_dense(cur) {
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
    }
    assert!(open.len() >= 6, "expected 6-node path from hoa start");
    let root_prune = open[1];
    let empty_m = OrdMap::new();

    let p0 = graph.preview_respec_subtree(&RespecRequest {
        open_ids: &open,
        active_masteries: &empty_m,
        realm_index: 0,
        root_node_id: root_prune,
        gd: Some(gd),
        unallocate_orphaned_masteries: true,
        mastery_idx: None,
    });
    assert!(p0.ok);
    assert_eq!(p0.cost_lt, 0);
    assert_eq!(p0.pill_cost, 0);

    let p1 = graph.preview_respec_subtree(&RespecRequest {
        open_ids: &open,
        active_masteries: &empty_m,
        realm_index: 1,
        root_node_id: root_prune,
        gd: Some(gd),
        unallocate_orphaned_masteries: true,
        mastery_idx: None,
    });
    assert!(p1.ok);
    assert!(p1.cost_lt > 0);
    assert_eq!(
        p1.pill_cost,
        subtree_respec_pill_cost(p1.nodes_to_remove.len(), Some(gd))
    );
    assert!(p1.pill_cost >= 2);
}
