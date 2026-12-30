//! V1 test migration cluster **M04** (8 v1 GdUnit4 suites -> `sim-rules`): Dao Do v5 BFS,
//! `path_to`, scaling/Chaos gate/caps, 70 effects + 0 pending + Hundred Refinements,
//! 863/863 Cluster Masteries + 58 keystones, 5 out-of-fight effects, 301-Way lint/glimpses/Avatar.

use std::collections::{BTreeSet, VecDeque};
use std::hash::Hash;
use std::path::PathBuf;
use std::sync::OnceLock;

use sim_core::{OrdMap, gmath};
use sim_data::{
    AssetSource, DaoDoEdge, DaoDoMapDef, DaoDoNodeDef, DaoWayDef, DataVal, FsAssetSource, GameData,
    PersonRecord, ScopedModDef, parse_json_strict,
};
use sim_rules::character::{
    self, BeastRecordView, BeastSlotInput, LinhCan, ModKind, ModSource, SheetContext, StatSheet,
    beasts,
};
use sim_rules::dao::allocator_tables::KS_NEVER_GREEDY_SET;
use sim_rules::dao::mastery::{self, MasteryAllocState, MasteryIndex, VALID_GROUPS};
use sim_rules::dao::tree::{self, AllocateRequest, DaoDoGraph, NodeIx, NodeKind, RespecRequest};
use sim_rules::dao::way::{self, BuildSignals, DaoWayCatalog, WayCharState};
use sim_rules::dao::{self, AllocatePlan, RootState, ScaledMod, VariantMeta, way_tables as wt};
use sim_rules::{crafting::herbs, cultivation::ladder};

type Ms = [ModSource];

struct Bundle {
    src: FsAssetSource,
    gd: GameData,
    g: DaoDoGraph,
    ways: DaoWayCatalog,
}

fn shared() -> Result<&'static Bundle, &'static str> {
    static B: OnceLock<Result<Bundle, String>> = OnceLock::new();
    let res = B.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let src = FsAssetSource::new(dir, None);
        let gd = GameData::load(&src).map_err(|e| e.to_string())?;
        let g = DaoDoGraph::from_game_data(&gd).map_err(|e| e.to_string())?;
        let ways = DaoWayCatalog::from_game_data(&gd).map_err(|e| e.to_string())?;
        Ok(Bundle { src, gd, g, ways })
    });
    res.as_ref().map_err(String::as_str)
}

fn eq(a: f64, b: f64) -> bool {
    (a - b).abs() < 1e-5
}

fn om<K: Eq + Hash, V>(it: impl IntoIterator<Item = (K, V)>) -> OrdMap<K, V> {
    let mut m = OrdMap::new();
    for (k, v) in it {
        m.insert(k, v);
    }
    m
}

fn root(el: &[(&str, f64)], va: &[(&str, f64)], gd: Option<&GameData>) -> RootState {
    let mut r = RootState {
        elements: om(el.iter().map(|&(k, v)| (k.into(), v))),
        variants: om(va.iter().map(|&(k, v)| (k.into(), v))),
        road: OrdMap::new(),
    };
    if let Some(g) = gd
        && !r.variants.is_empty()
    {
        r.recompute_derived(&VariantMeta::from_game_data(g));
    }
    r
}

fn root5(e: [f64; 5], va: &[(&str, f64)], gd: &GameData) -> RootState {
    let ks = ["moc", "hoa", "tho", "kim", "thuy"];
    root(&ks.into_iter().zip(e).collect::<Vec<_>>(), va, Some(gd))
}

fn to_mods(ms: Vec<ScaledMod>, k: ModKind) -> Vec<ModSource> {
    let f = |m: ScaledMod| ModSource::scoped(m.source, m.stat, m.value, k, m.scope);
    ms.into_iter().map(f).collect()
}

fn person(ks: &str, v: f64, rl: i64) -> PersonRecord {
    let mut lc = LinhCan::new();
    for k in ks.split(' ') {
        lc.elements.insert(k.into(), v);
    }
    let mut p = PersonRecord::default();
    lc.write_to_person(&mut p);
    p.realm_index = rl;
    p
}

fn sh3(gd: &GameData, p: &PersonRecord, m: (&Ms, &Ms, &Ms), he: &[String]) -> [StatSheet; 3] {
    let c = SheetContext {
        dao_do_mods: m.0,
        mastery_mods: m.1,
        way_mods: m.2,
        held_effects: he,
        ..Default::default()
    };
    let f = character::build_with_context(gd, p, &c, &[]);
    let n = character::build_numeric(p, gd, &c);
    let pre = character::build_combat_pre_item(p, gd, &c);
    [f, n, pre.clone_and_apply_items(p, gd, &c)]
}

fn smod(s: &str, v: f64, w: f64) -> ScopedModDef {
    ScopedModDef {
        stat: s.into(),
        value: v,
        w: Some(w),
        scope: vec![],
    }
}

fn wstate(ws: &[&str], open: OrdMap<String, Vec<u32>>, pts: u32, av: Option<&str>) -> WayCharState {
    WayCharState {
        ways_unlocked: ws.iter().map(|w| (*w).into()).collect(),
        way_nodes_open: open,
        tree_points: pts,
        avatar_way_id: av.map(str::to_owned),
        ..Default::default()
    }
}

fn pa(b: &Bundle, o: &[u32], pts: u32, rl: u32, c: &[u32], r: &RootState, id: u32) -> AllocatePlan {
    let req = AllocateRequest {
        open_ids: o,
        tree_points: pts,
        realm_index: rl,
        held_caps: c,
        root: r,
        node_id: id,
    };
    b.g.plan_allocate(&req, &b.gd)
}

fn bfs_dists(b: &Bundle, open: &[u32], r: &RootState, rl: u32) -> Vec<i32> {
    let (g, gd) = (&b.g, &b.gd);
    let meta = VariantMeta::from_game_data(gd);
    let gp = f64::from(gd.dao_do_tree.chaos_gate_purity);
    let mut mask = u8::from(!g.gate_open(r, &meta, gp)) * tree::NODE_FLAG_GATED;
    mask |= u8::from(rl < gd.dao_do_tree.cap_realm_min) * tree::NODE_FLAG_HAS_CAP;
    let (mut dist, mut q) = (vec![-1_i32; g.nodes.len()], VecDeque::new());
    for ix in open.iter().filter_map(|&raw| g.to_dense(raw)) {
        dist[ix.0 as usize] = 0;
        q.push_back(ix.0);
    }
    while let Some(u) = q.pop_front() {
        let nd = dist[u as usize] + 1;
        for &nb in g.neighbors_dense(NodeIx(u)) {
            if dist[nb as usize] < 0 && (mask == 0 || (g.nodes[nb as usize].flags & mask) == 0) {
                dist[nb as usize] = nd;
                q.push_back(nb);
            }
        }
    }
    dist
}

fn eff_live(gd: &GameData, e: &str) -> bool {
    wt::GDSCRIPT_HANDLED_EFFECTS.contains(&e)
        || gd.combat_effects.get_by_key(e).is_some_and(|d| {
            let mut b = !d.records.is_empty() || !d.lines.is_empty() || !d.sheet_from.is_empty();
            b |= !d.static_mods.is_empty() || !d.pool_more.is_empty() || !d.free_slots.is_empty();
            b |= !d.art_tag_grant.is_empty() || !d.stack_alias.is_empty() || !d.states.is_empty();
            b |= !d.counters.is_empty() || d.unscoped_to_scope.is_some() || d.reserve.is_some();
            b |= d.host.is_some() || d.no_ward || d.body_as_l3 || d.disable_full_set;
            b |= d.diagram_always || d.carried_ground || d.only_tag.is_some();
            !d.not_run && !d.lore_only && b
        })
}

fn lint_ways(ways: &[DaoWayDef], gd: &GameData, check_open: bool) -> BTreeSet<&'static str> {
    let forb = "resist_cap_pct evade_cap_pct block_cap_pct root_purity_mult";
    let c = &gd.dao_constants;
    let ws = c.dao_premium * f64::from(c.dao_node_cost) * 1.2;
    let (w_tol, dm) = (ws * c.dao_node_tol + 1e-6, c.dao_capstone_depth as i32);
    let (mut errs, mut by_id, mut open_n) = (BTreeSet::new(), OrdMap::new(), 0_u32);
    for w in ways {
        by_id.insert(w.id.as_str(), w);
        open_n += u32::from(w.req.as_map().is_none_or(OrdMap::is_empty));
        let mut f = |b: bool, t: &'static str| {
            if b {
                errs.insert(t);
            }
        };
        let n = w.nodes.len();
        let ok_n = (c.dao_node_min as usize..=c.dao_node_max as usize).contains(&n);
        let bad01 = w.facets.len() != 5 || w.theme_stats.is_empty() || !ok_n;
        f(bad01, "AC-DAO-01");
        let mut adj = vec![Vec::new(); n];
        for e in &w.edges {
            let (u, v) = (e.from as usize, e.to as usize);
            if u == v || u >= n || v >= n {
                f(true, "dangling");
                continue;
            }
            adj[u].push(e.to);
            adj[v].push(e.from);
        }
        let mut dist = vec![-1_i32; n];
        if (w.start_id as usize) < n {
            dist[w.start_id as usize] = 0;
            let mut q = VecDeque::from([w.start_id]);
            while let Some(u) = q.pop_front() {
                for &v in &adj[u as usize] {
                    if dist[v as usize] < 0 {
                        dist[v as usize] = dist[u as usize] + 1;
                        q.push_back(v);
                    }
                }
            }
        }
        f(dist.contains(&-1), "unreachable");
        let mut cult = 0.0_f64;
        for (i, nd) in w.nodes.iter().enumerate() {
            let row = nd.mod_row.and_then(|r| w.mods.get(usize::from(r)));
            let ms = row.map_or(&[][..], Vec::as_slice);
            let mut nw = 0.0_f64;
            for m in ms {
                nw += m.w.unwrap_or(0.0);
                if m.stat == "cultivation_speed_pct" {
                    cult += m.value;
                }
                f(forb.split(' ').any(|x| x == m.stat), "AC-DAO-22");
            }
            match nd.kind.as_str() {
                "R" | "s" => f(ms.is_empty() || (nw - ws).abs() > w_tol, "AC-DAO-01"),
                "N" | "K" => {
                    f(nd.kind == "K" && dist[i] >= 0 && dist[i] < dm, "depth");
                    let eff = nd.effect.as_deref().is_some_and(|e| eff_live(gd, e));
                    f(ms.is_empty() && nd.art_id.is_none() && !eff, "MP-04");
                }
                _ => {}
            }
        }
        f(cult > c.dao_rate_cap_pct + 1e-6, "AC-DAO-26");
    }
    for w in ways {
        for nd in &w.nodes {
            let back = format!("{}:{}", w.id, nd.local_id);
            for r in &nd.rivals {
                let Some((rw, rn)) = r.split_once(':') else {
                    continue;
                };
                let ri = rn.parse::<usize>().ok();
                let on = ri.and_then(|i| by_id.get(rw)?.nodes.get(i));
                if !on.is_some_and(|o| o.kind == "K" && o.rivals.contains(&back)) {
                    errs.insert("asym");
                }
            }
        }
    }
    if check_open && open_n < c.dao_open_min {
        errs.insert("AC-DAO-21");
    }
    errs
}

#[test]
fn m04_01_dao_do_v5_bfs_reachability_roads_and_starts() {
    let b = shared().expect("b");
    let (gd, g) = (&b.gd, &b.g);
    assert!(g.nodes.len() == tree::V5_NODE_COUNT && g.starts.len() == 11);
    let (mut road, mut ks, mut gated) = (0_usize, 0_usize, 0_usize);
    for nd in &g.nodes {
        gated += usize::from((nd.flags & tree::NODE_FLAG_GATED) != 0);
        ks += usize::from(nd.kind == NodeKind::Keystone);
        if nd.kind == NodeKind::Road {
            road += 1;
            assert!(!nd.grants.is_empty() && nd.mods.is_empty());
            assert!(nd.cap.is_none() && nd.effect.is_none());
        }
    }
    assert!(road == 751 && ks == 58 && gated == 817);
    let rem = [7613, 7614, 7617, 7618, 7621, 7622];
    assert!(rem.iter().all(|&i| g.node(i).is_none()));
    let chaos = root5([50.0; 5], &[("hon_don", 50.0)], gd);
    for (_, &sid) in g.starts.iter() {
        let d = bfs_dists(b, &[sid], &chaos, 4);
        assert!(d.iter().filter(|&&x| x >= 0).count() == tree::V5_NODE_COUNT);
    }
    let ord = root(&[("hoa", 86.0), ("kim", 40.0)], &[], Some(gd));
    let d_ord = bfs_dists(b, &[36], &ord, 2);
    assert!(d_ord.iter().filter(|&&x| x >= 0).count() == 7249);
    assert!(g.path_to(&[36], &ord, 2, gd, 2843).is_empty());
    assert!(pa(b, &[36], 10, 2, &[], &ord, 2843).reason_code == "chaos_gate_closed");
}

#[test]
fn m04_02_dao_do_path_to_scaling_chaos_gate_and_caps() {
    let b = shared().expect("b");
    let (gd, g, meta) = (&b.gd, &b.g, VariantMeta::from_game_data(&b.gd));
    let gp = f64::from(gd.dao_do_tree.chaos_gate_purity);
    let r1 = |k, v| root(&[(k, v)], &[], Some(gd));
    let f70 = r1("hoa", 70.0);
    let (mut cu, mut cg, mut c16) = (0_u32, 0_u32, 0_u32);
    for n in &g.nodes {
        let gt = (n.flags & tree::NODE_FLAG_GATED) != 0;
        if n.cap.is_some() {
            cu = if !gt { n.raw_id } else { cu };
            cg = if gt { n.raw_id } else { cg };
            c16 = if n.cap == Some(16) { n.raw_id } else { c16 };
        }
    }
    let r_fe = root(&[("hoa", 70.0), ("tho", 45.0)], &[], Some(gd));
    let r_c = root5([50.0; 5], &[("hon_don", 70.0)], gd);
    for (r, rl) in [(&r_fe, 1), (&r_c, 4)] {
        let s = g.npc_start(r, &meta).expect("s");
        let dist = bfs_dists(b, &[s], r, rl);
        for t in [2131, cu, 2843, cg] {
            let p1 = g.path_to(&[s], r, rl, gd, t);
            let td = g.to_dense(t).map_or(-1, |ix| dist[ix.0 as usize]);
            assert!(p1 == g.path_to(&[s], r, rl, gd, t));
            let ok =
                (td <= 0 && p1.is_empty()) || (p1.len() == td as usize && p1.last() == Some(&t));
            assert!(ok);
        }
    }
    let sm = |w| vec![smod("attack_pct", w, w)];
    let mk = |id, w| DaoDoNodeDef {
        id,
        kind: if id == 1 { "start" } else { "small" }.into(),
        area: if id == 1 { "exact" } else { "el:hoa" }.into(),
        mods: if w > 0.0 { sm(w) } else { vec![] },
        ..Default::default()
    };
    let es = [(1, 3), (1, 2), (3, 6), (2, 6)].map(|(from, to)| DaoDoEdge { from, to });
    let mut dm = DaoDoMapDef {
        baseline: "t".into(),
        starts: om([("hoa".into(), 1)]),
        nodes: vec![mk(1, 0.0), mk(2, 2.0), mk(3, 2.0), mk(6, 5.0)],
        edges: es.to_vec(),
        ..Default::default()
    };
    let g1 = DaoDoGraph::from_map(&dm).expect("tg");
    assert!(g1.path_to(&[1], &f70, 2, gd, 6) == [2, 6]);
    dm.nodes[2].mods = sm(4.0);
    let g2 = DaoDoGraph::from_map(&dm).expect("tg2");
    assert!(g2.path_to(&[1], &f70, 2, gd, 6) == [3, 6]);
    let sc = |id, r: &RootState| g.node_scale(id, r, &meta, gp);
    let mut ru30 = r1("kim", 60.0);
    ru30.road.insert("hoa".into(), 30.0);
    assert!(eq(sc(690, &r1("hoa", 60.0)), 1.10) && eq(sc(690, &r1("hoa", 140.0)), 1.90));
    assert!(eq(sc(690, &r1("kim", 60.0)), 0.25) && eq(sc(690, &ru30), 0.55));
    assert!(eq(sc(1455, &r1("moc", 60.0)), 0.675));
    for n in &g.nodes {
        assert!(n.kind != NodeKind::Keystone || eq(sc(n.raw_id, &f70), 1.0));
    }
    let mut live_r = r1("hoa", 60.0);
    let bv = g.node(690).expect("fm").mods[0].value;
    let v1 = g.collect_mods(&[36, 690], &live_r, gd)[0].value;
    live_r.elements.insert("hoa".into(), 80.0);
    let v2 = g.collect_mods(&[36, 690], &live_r, gd)[0].value;
    assert!(eq(v1, bv * 1.10) && eq(v2, bv * 1.30));
    let mut at30 = root5([70.0, 30.0, 40.0, 50.0, 60.0], &[], gd);
    assert!(!g.gate_open(&at30, &meta, gp));
    let rp = pa(b, &[36], 1, 2, &[], &at30, 42);
    assert!(rp.ok && eq(rp.road_grants.get("hoa").copied().unwrap_or(0.0), 0.5));
    at30.road.insert("hoa".into(), 0.5);
    assert!(g.gate_open(&at30, &meta, gp));
    let at31 = root5([70.0, 31.0, 40.0, 50.0, 60.0], &[], gd);
    let c55 = root(&[("hoa", 86.0)], &[("hon_don", 55.0)], None);
    assert!(eq(sc(2843, &at31), 0.81) && g.gate_open(&c55, &meta, gp) && eq(sc(2843, &c55), 1.05));
    let caps: BTreeSet<u32> = g.nodes.iter().filter_map(|n| n.cap).collect();
    assert!(caps.len() == 25 && caps.first() == Some(&1) && caps.last() == Some(&25));
    let (nbs, c16_nb) = (g.neighbors(cu), g.neighbors(c16));
    assert!(pa(b, &nbs, 5, 1, &[], &at31, cu).reason_code == "realm_too_low");
    assert!(pa(b, &nbs, 5, 2, &[], &at31, cu).ok);
    assert!(pa(b, &c16_nb, 5, 2, &[17], &c55, c16).reason_code == "cap_conflict");
}

#[test]
fn m04_03_dao_do_effects_zero_pending_and_hundred_refinements() {
    let b = shared().expect("b");
    let (gd, g) = (&b.gd, &b.g);
    let mut names = BTreeSet::new();
    for n in &g.nodes {
        if let Some(e) = n.effect.as_deref() {
            names.insert(dao::base_effect_name(e));
        }
    }
    assert!(names.len() == 70);
    for e in &names {
        assert!(gd.combat_effects.get_by_key(e).expect(e).source == "Đạo Đồ");
    }
    let p = person("hoa tho", 60.0, 2);
    let r = root(&[("hoa", 60.0), ("tho", 60.0)], &[], Some(gd));
    let hr_m = to_mods(g.collect_mods(&[9012], &r, gd), ModKind::Tree);
    let [sf, sn, _] = sh3(gd, &p, (&hr_m, &[], &[]), &g.held_effects(&[9012]));
    let exp = 0.5 * sf.total("artifact_power_pct");
    assert!(exp > 10.0 && (sf.total("attack_pct") - exp).abs() < 0.05);
    assert!(eq(sn.total("attack_pct"), sf.total("attack_pct")));
    assert!(eq(sf.total("art_speed_pct"), -20.0));
    let raw = b.src.read_bytes("dao_do_map.json").expect("map");
    let dv = DataVal::from_json(&parse_json_strict(&raw, "dao_do_map.json").expect("j"));
    for n in dv.get("nodes").and_then(DataVal::as_list).expect("nodes") {
        let pnd = n.get("pending").and_then(DataVal::as_list);
        assert!(!pnd.is_some_and(|l| !l.is_empty()));
    }
    let all5 = root5([60.0; 5], &[], gd);
    let p5 = person("moc hoa tho kim thuy", 60.0, 2);
    let live11 = "2302:dan_doc_resist_pct 2349:dan_doc_resist_pct 3105:formation_power_pct \
        3258:ward_efficiency_pct 4427:refine_grade_chance 4463:refine_grade_chance \
        4843:talisman_power_pct 4996:cultivation_speed_pct 5189:talisman_power_pct \
        6585:taming_chance 6607:taming_chance";
    for tok in live11.split(' ') {
        let (ns, st) = tok.split_once(':').expect("t");
        let nid: u32 = ns.parse().expect("id");
        assert!(gd.character_stat_labels.labels.contains_key(st));
        let nm = to_mods(g.collect_mods(&[nid], &all5, gd), ModKind::Tree);
        assert!(sh3(gd, &p5, (&nm, &[], &[]), &[])[0].total(st) > 0.0);
    }
}

#[test]
fn m04_04_dao_do_mastery_863_clusters_budget_uniqueness_and_respec() {
    let b = shared().expect("b");
    let (gd, g) = (&b.gd, &b.g);
    let idx = MasteryIndex::build(g, &gd.dao_do_masteries);
    assert!(gd.dao_do_masteries.budget_by_realm == [1, 1, 2, 4, 8]);
    let (mut opts, lbl) = (BTreeSet::new(), &gd.character_stat_labels.labels);
    for gid in VALID_GROUPS {
        let grp = gd.dao_do_masteries.groups.get(gid).expect(gid);
        assert!(grp.options.len() == 5);
        for o in &grp.options {
            assert!(opts.insert(o.id.clone()) && o.mods.iter().all(|m| lbl.contains_key(&m.stat)));
        }
    }
    assert!(opts.len() == 95 && idx.non_keystone_clusters.len() == 863);
    assert!(idx.keystone_clusters.len() == 58);
    let (mut rep, em, mut vit, mut fire) = (BTreeSet::new(), OrdMap::new(), Vec::new(), Vec::new());
    for &cid in &idx.non_keystone_clusters {
        let gid = idx.cluster_group(cid).expect("grp");
        let nts = idx.cluster_notables.get(&cid).expect("n");
        let all_n = idx.cluster_nodes.get(&cid).expect("a");
        assert!(VALID_GROUPS.contains(&gid) && !nts.is_empty() && all_n.len() >= 3);
        rep.insert(gid);
        if gid == "vitality_regen" && vit.len() < 2 {
            vit.push(cid);
        } else if gid == "fire_offense" && fire.len() < 2 {
            fire.push(cid);
        }
    }
    assert!(rep.len() == 19);
    let ms = |o, pts| MasteryAllocState {
        open_ids: o,
        active_masteries: &em,
        points_total: pts,
    };
    let ca = |o, pts, c, id| idx.can_allocate(g, &ms(o, pts), gd, c, id).unwrap_err().0;
    for &kc in &idx.keystone_clusters {
        let kns = idx.cluster_notables.get(&kc).expect("kn");
        assert!(idx.cluster_group(kc).is_none() && kns.is_empty());
        assert!(ca(&[36], 8, kc, "fire_cluster_amp") == "invalid_cluster");
    }
    let rl = |r| ladder::realm_of_level(gd, ladder::stage_first_level(gd, r, 0)) as u32;
    for (r, w) in [1_u32, 1, 2, 4, 8].into_iter().enumerate() {
        assert!(mastery::points_total(rl(r as i64), 0, gd) == w);
    }
    assert!(ladder::realm_of_level(gd, 1) == 0 && mastery::points_total(rl(4), 0, gd) == 8);
    let (va, vb, fa) = (vit[0], vit[1], fire[0]);
    let (bs, sr, fc) = (
        "vitality_blood_sea",
        "vitality_steady_regen",
        "fire_cluster_amp",
    );
    let cn = |c| idx.cluster_nodes.get(&c).expect("cn");
    let n0 = |c| idx.cluster_notables.get(&c).expect("n")[0];
    let mut small = cn(va).clone();
    small.retain(|&i| g.node(i).is_some_and(|n| n.kind != NodeKind::Notable));
    let ov = vec![36, n0(va), n0(vb), n0(fa)];
    assert!(ca(&small, 4, va, bs) == "cluster_locked");
    assert!(ca(&ov, 0, va, bs) == "insufficient_points");
    assert!(ca(&ov, 4, va, fc) == "group_mismatch");
    let fb = |pts, c1, o1: &str, c2, o2: &str, code| {
        let rq = [(c1, o1.to_owned()), (c2, o2.to_owned())];
        let bp = idx.plan_allocate_batch(g, &ms(&ov, pts), 3, gd, &rq);
        !bp.ok && bp.reason_code == code && bp.final_masteries.is_empty()
    };
    assert!(fb(4, va, bs, vb, bs, "already_taken_globally"));
    assert!(fb(4, va, bs, va, sr, "duplicate_cluster_in_batch"));
    assert!(fb(4, va, bs, fire[1], fc, "cluster_locked"));
    assert!(fb(1, va, bs, fa, fc, "insufficient_points"));
    let rq_ok = [(va, bs.into()), (fa, fc.into())];
    let ok_b = idx.plan_allocate_batch(g, &ms(&ov, 4), 3, gd, &rq_ok);
    assert!(ok_b.ok && ok_b.spent == 2 && ok_b.reallocate_fee_lt == 0);
    let mut cl_open = vec![36];
    cl_open.extend(cn(fa));
    let rf = root(&[("hoa", 80.0)], &[], Some(gd));
    let dm = to_mods(g.collect_mods(&cl_open, &rf, gd), ModKind::Tree);
    let m_map = om([(fa, fc.into())]);
    let mr = idx.collect_mods(g, &cl_open, &m_map, &rf, gd);
    let mm = to_mods(mr, ModKind::Tree);
    let [sf, sn, sc] = sh3(gd, &person("hoa", 80.0, 4), (&dm, &mm, &[]), &[]);
    for s in sf.stat_keys() {
        assert!(eq(sn.total(&s), sf.total(&s)) && eq(sc.total(&s), sf.total(&s)));
    }
    let (sl, st) = (sc.scoped_lines(), "attack_pct");
    assert!(sl.iter().any(|l| l.stat == st && l.scope == ["hoa"]));
    let br_p = g.path_to(&[36], &rf, 2, gd, n0(fa));
    let mut b_open = vec![36];
    b_open.extend(&br_p);
    let mut req = RespecRequest {
        open_ids: &b_open,
        active_masteries: &m_map,
        realm_index: 2,
        root_node_id: br_p[0],
        gd: Some(gd),
        unallocate_orphaned_masteries: false,
        mastery_idx: Some(&idx),
    };
    assert!(g.preview_respec_subtree(&req).reason_code == "would_orphan_mastery");
    assert!(idx.can_unallocate(&m_map, 2, gd, fa) == Ok(mastery::reallocate_cost_lt(2, gd)));
    req.active_masteries = &em;
    let ok_r = g.preview_respec_subtree(&req);
    assert!(ok_r.ok && ok_r.mastery_cost_lt == 0);
}

#[test]
fn m04_05_dao_do_out_of_fight_and_hybrid_effects() {
    let b = shared().expect("b");
    let (gd, g) = (&b.gd, &b.g);
    let ks5 = "Spirit Garden|Sun That Never Sets|Alchemist's Heart|Earth Vein Tap|Burning Lifespan";
    for k in ks5.split('|') {
        let d = gd.combat_effects.get_by_key(k).expect(k);
        assert!(!d.not_run && !d.pending && KS_NEVER_GREEDY_SET.contains(&k));
    }
    let sg = gd.combat_effects.get_by_key("Spirit Garden").expect("sg");
    assert!(sg.host.as_deref() == Some("herb_field"));
    let el = [("moc", 60.0), ("thuy", 60.0), ("hoa", 60.0)];
    let (r, p) = (root(&el, &[], Some(gd)), person("moc thuy hoa", 60.0, 2));
    let lc = LinhCan::from_person(&p);
    let sh0 = &sh3(gd, &p, (&[], &[], &[]), &[])[0];
    let sg_m = to_mods(g.collect_mods(&[6496], &r, gd), ModKind::Tree);
    let sh_sg = &sh3(gd, &p, (&sg_m, &[], &[]), &g.held_effects(&[6496]))[0];
    let mg = character::herb_growth(&lc, gd, sh_sg).total;
    assert!(mg > character::herb_growth(&lc, gd, sh0).total);
    let dp = character::field_plots(&lc, gd, sh_sg, 2).total;
    assert!(eq(dp - character::field_plots(&lc, gd, sh0, 2).total, 1.0));
    let s1 = herbs::herb_growth_years(gd, "hoang_tinh_sam", 1.0, mg, 1.0);
    let s2 = herbs::herb_growth_years(gd, "hoang_tinh_sam", 2.0, mg, 1.0);
    assert!(eq(s2, s1 * 2.0) && eq(herbs::years_until(0.0, 10.0, mg, 1.0), 10.0 / mg));
    let bi = |has_spirit_garden| BeastSlotInput {
        than_hon_eff: 120.0,
        beast_slots_stat: 0.0,
        has_cap16: true,
        has_spirit_garden,
    };
    let b1 = BeastRecordView {
        id: "b1".into(),
        alive: true,
        active_in_combat: true,
        loyalty: 80.0,
        ..Default::default()
    };
    let mut b2 = b1.clone();
    b2.id = "b2".into();
    assert!(beasts::beast_slots_total(gd, &bi(false)) >= 3);
    assert!(beasts::beast_slots_total(gd, &bi(true)) == 1);
    assert!(beasts::active_companions(gd, 2, &[b1, b2]).len() == 2);
    let sun_h = g.held_effects(&[8995]);
    let sc = SheetContext {
        held_effects: &sun_h,
        ..Default::default()
    };
    let stm = [ModSource::plain("T", "stealth", 45.0)];
    let sh_sun = character::build_with_context(gd, &p, &sc, &stm);
    let mut sh_sn = character::build_numeric(&p, gd, &sc);
    sh_sn.add_mod(ModSource::plain("T", "stealth", 45.0));
    assert!(sh_sun.total("stealth") == 0.0 && sh_sun.explain("stealth").total == 0.0);
    assert!(sh_sn.total("stealth") == 0.0);
    assert!(g.is_capability_suppressed(dao::CAP_CONCEALED_BREATH, &sun_h));
    assert!(!g.is_capability_suppressed(dao::CAP_CONCEALED_BREATH, &[]));
    assert!(!g.is_capability_suppressed(16, &sun_h));
    let (st, ek) = (
        sh_sun.explain("tam_ma_resist_pct").steps,
        dao::EFFECT_SUN_NEVER_SETS,
    );
    let tm: Vec<_> = st.iter().filter(|s| s.label_key.contains(ek)).collect();
    assert!(tm.len() == 1 && eq(tm[0].value, -30.0));
    assert!(eq(character::resisted_tam_ma(gd, &sh_sun, 10.0), 13.0));
    let sh_ah = &sh3(gd, &p, (&[], &[], &[]), &g.held_effects(&[2978]))[0];
    let d0 = character::dan_doc_decay(&lc, gd, sh0).total;
    assert!(eq(character::dan_doc_decay(&lc, gd, sh_ah).total, d0 * 0.5));
    let act = |e: &str, k, v| {
        let d = gd.combat_effects.get_by_key(e).expect(e);
        d.records
            .iter()
            .flat_map(|r| &r.actions)
            .any(|a| a.payload.get(k).and_then(DataVal::as_f64) == Some(v))
    };
    let bl_k = "Burning Lifespan";
    assert!(act("Alchemist's Heart", "pill_double", 1.0) && act(bl_k, "share", 0.02));
    assert!(act("Earth Vein Tap", "regen", 0.0175) && act("Earth Vein Tap", "no_regen", 1.0));
    let bl = gd.combat_effects.get_by_key(bl_k).expect("bl");
    let (cs, cid) = (&bl.counters, "nhien_tho");
    assert!(cs.iter().any(|c| c.id == cid && c.cap == Some(1.0)));
    assert!(g.node(3839).is_some() && g.node(2893).is_some());
    assert!(gd.realms.iter().nth(1).map(|(_, _, rm)| rm.lifespan) == Some(200));
}

#[test]
fn m04_06_dao_way_301_structural_lint_negative_fixtures_and_signals() {
    let b = shared().expect("b");
    let (gd, cat) = (&b.gd, &b.ways);
    assert!(cat.ways.len() == 301 && gd.dao_constants.dao_node_cost == 2);
    let all: Vec<_> = gd.dao_ways.iter().map(|(_, _, w)| w.clone()).collect();
    let is_open = |w: &&DaoWayDef| w.req.as_map().is_none_or(OrdMap::is_empty);
    assert!(all.iter().filter(is_open).count() == 270 && lint_ways(&all, gd, true).is_empty());
    let ky = cat.way("ky_craft").expect("ky");
    let mut ky_ids: Vec<_> = ky.capstone_depths().keys().copied().collect();
    ky_ids.push(ky.start_id);
    let ky_st = wstate(&["ky_craft"], om([("ky_craft".into(), ky_ids)]), 0, None);
    let ky_m = to_mods(way::add_mods(cat, &ky_st), ModKind::Way);
    let ky_sh = &sh3(gd, &person("kim", 65.0, 2), (&[], &[], &ky_m), &[])[0];
    assert!(ky_sh.total("artifact_power_pct") >= 20.0 && ky_sh.total("talisman_power_pct") >= 20.0);
    assert!(ky_sh.total("refine_grade_chance") >= 20.0);
    assert!(gd.combat_engine.prep_choices.len() == 13 && gd.dao_prep_choices.len() == 13);
    for (_, sp) in gd.combat_engine.prep_choices.iter() {
        let es = &cat.way(&sp.way).expect("w").node_effects;
        assert!(es.contains(&Some(sp.requires_effect.clone())));
    }
    let k_def = gd.dao_ways.get_by_key("kiem").expect("k").clone();
    let t_def = gd.dao_ways.get_by_key("thoi").expect("t").clone();
    let sl = vec![k_def, t_def];
    let fid = |w: &DaoWayDef, k| w.nodes.iter().find(|n| n.kind == k).expect(k).local_id;
    let (s0_id, k0_id, s1_id) = (fid(&sl[0], "s"), fid(&sl[0], "K"), fid(&sl[1], "s"));
    let mr = sl[0].nodes[s0_id as usize].mod_row.expect("mr") as usize;
    let tags = "dangling unreachable unreachable AC-DAO-01 depth MP-04 AC-DAO-22 AC-DAO-26";
    for (i, tag) in tags.split(' ').enumerate() {
        let mut s = sl.clone();
        match i {
            0 => s[0].edges.push(DaoDoEdge { from: 0, to: 9999 }),
            1 => s[0].start_id = 9999,
            2 => s[0].edges.retain(|e| e.from != s0_id && e.to != s0_id),
            3 => s[0].mods[mr] = vec![smod("attack_pct", 3.0, 3.0)],
            4 => s[0].edges.push(DaoDoEdge { from: 0, to: k0_id }),
            5 => {
                let kn = &mut s[0].nodes[k0_id as usize];
                (kn.mod_row, kn.art_id, kn.effect) = (None, None, Some("Dead".into()));
            }
            6 => s[0].mods[mr] = vec![smod("resist_cap_pct", 2.4, 2.4)],
            _ => {
                s[1].mods
                    .push(vec![smod("cultivation_speed_pct", 11.0, 2.4)]);
                s[1].nodes[s1_id as usize].mod_row = Some((s[1].mods.len() - 1) as u16);
            }
        }
        assert!(lint_ways(&s, gd, false).contains(tag), "{tag}");
    }
    assert!(lint_ways(&sl, gd, true).contains("AC-DAO-21"));
    let (mut scopes, mut tstats, mut cats) = (BTreeSet::new(), BTreeSet::new(), BTreeSet::new());
    for w in cat.ways.values() {
        cats.insert(w.category.as_str());
        scopes.extend(w.scopes.iter().map(String::as_str));
        tstats.extend(w.theme_stats.iter().map(String::as_str));
    }
    for (_, bid, _) in gd.combat_bases.iter() {
        if let Some((sc, cn)) = wt::item_base_signal(bid) {
            assert!(scopes.contains(sc) && cats.contains(cn));
        }
    }
    for gid in VALID_GROUPS {
        let ms = wt::mastery_group_signal(gid).expect(gid);
        assert!(cats.contains(ms.category) && ms.scopes.iter().all(|s| scopes.contains(s)));
        assert!(ms.stats.iter().all(|s| tstats.contains(s)));
    }
    let (has, sw) = (|w: &&str| cat.way(w).is_some(), wt::SECT_SIGNATURE_WAYS);
    assert!(sw.iter().flat_map(|(_, l)| *l).all(has));
    assert!(wt::GENERIC_SECT_SIGNATURE_WAYS.iter().all(has));
    assert!(wt::ROGUE_SIGNATURE_WAYS.iter().all(has));
    for tag in "kim moc thuy hoa tho bang loi phong hon_don sword companion soul".split(' ') {
        assert!(wt::affinity_tag_ways(tag).iter().all(has));
    }
}

#[test]
fn m04_07_dao_way_avatar_half_scale_glimpses_reroll_and_respec() {
    let b = shared().expect("b");
    let (gd, cat) = (&b.gd, &b.ways);
    let kiem = cat.way("kiem").expect("kiem");
    let mut nids = Vec::new();
    let has_u = |id| kiem.mods_of(id).iter().any(|m| m.scope.is_empty());
    for n in &kiem.nodes {
        if n.local_id > 0 && nids.len() < 10 && has_u(n.local_id) {
            nids.push(n.local_id);
        }
    }
    let ko = om([("kiem".into(), nids.clone())]);
    let p_av = person("kim", 60.0, 4);
    let base = &sh3(gd, &p_av, (&[], &[], &[]), &[])[0];
    let wm = |av| way::add_mods(cat, &wstate(&["kiem"], ko.clone(), 0, av));
    let (mf, mh) = (
        to_mods(wm(None), ModKind::Way),
        to_mods(wm(Some("kiem")), ModKind::Way),
    );
    let sf = &sh3(gd, &p_av, (&[], &[], &mf), &[])[0];
    let [shf, shn, shc] = sh3(gd, &p_av, (&[], &[], &mh), &[]);
    let mut exp: OrdMap<String, f64> = OrdMap::new();
    for nid in &nids {
        for m in kiem.mods_of(*nid).iter().filter(|m| m.scope.is_empty()) {
            let u = 1.0 / character::stat_precision(gd, &m.stat);
            let cur = exp.get(&m.stat).copied().unwrap_or(0.0);
            let add = (gmath::floori((m.value * 0.5) * u + 1e-6) as f64) / u;
            exp.insert(m.stat.clone(), cur + add);
        }
    }
    let mut checked = 0_usize;
    for (s, &want) in exp.iter() {
        if (sf.total(s) - base.total(s)).abs() > 1e-6 {
            assert!(eq(shf.total(s) - base.total(s), want));
            assert!(eq(shn.total(s), shf.total(s)) && eq(shc.total(s), shf.total(s)));
            checked += 1;
        }
    }
    assert!(checked >= 1);
    let mut gs = wstate(&[], OrdMap::new(), 20, None);
    (gs.id, gs.realm_index, gs.sect_key) = ("gp".into(), 2, "phuong_minh".into());
    gs.root = root(&[("hoa", 75.0)], &[], Some(gd));
    let mut sig = BuildSignals::default();
    sig.categories.insert("companion".into(), 3.0);
    sig.scopes.insert("beast".into(), 2.5);
    let go = |s: &WayCharState, seed| way::glimpse_offers(cat, s, &sig, gd, seed, 0, "");
    let (o1, o2) = (go(&gs, "seed_m04"), go(&gs, "seed_m04"));
    assert!(o1.len() == 5 && o1 == o2 && o1.iter().collect::<BTreeSet<_>>().len() == 5);
    assert!(cat.way(&o1[0]).expect("s1").category == "companion");
    let so = way::glimpse_offers(cat, &gs, &BuildSignals::default(), gd, "s_soul", 0, "soul");
    assert!(cat.way(&so[0]).expect("ss").category == "soul");
    let mut rst = gs.clone();
    rst.ways_unlocked.extend(o1.iter().cloned());
    let (r1, r2) = (go(&rst, "seed_m04:reroll:1"), go(&rst, "seed_m04:reroll:1"));
    assert!(r1.len() == 5 && r1 == r2 && r1.iter().all(|w| !o1.contains(w)));
    let (hd, k) = (
        &cat.way("hon_don").expect("hd").node_effects,
        "Innate Understanding",
    );
    let iu = hd.iter().position(|e| e.as_deref() == Some(k)).expect("iu") as u32;
    gs.ways_unlocked.push("hon_don".into());
    gs.way_nodes_open.insert("hon_don".into(), vec![0, iu]);
    assert!(go(&gs, "s_iu").len() == 6);
    let hoa = cat.way("hoa").expect("hoa");
    let (n0, n1) = (hoa.neighbors(0), hoa.neighbors(0)[0]);
    let ok2 = |&&x: &&u32| x != 0 && !n0.contains(&x);
    let n2 = *hoa.neighbors(n1).iter().find(ok2).expect("n2");
    let mut ws = wstate(&["hoa"], om([("hoa".into(), vec![0, n1, n2])]), 20, None);
    ws.realm_index = 2;
    let pr = |id| way::preview_respec(cat, &ws, gd, "hoa", id);
    assert!(pr(0).unwrap_err().0 == "root_node" && pr(n1).unwrap_err().0 == "would_disconnect");
    let ks = &kiem.nodes;
    let rn = ks.iter().find(|n| !n.rivals.is_empty()).expect("rk");
    let (rbw, bn) = rn.rivals[0].split_once(':').expect("rv");
    let pa_n = cat.shortest_path("kiem", 0, rn.local_id);
    let mut pb = cat.shortest_path(rbw, 0, bn.parse::<u32>().expect("bn"));
    let lb = pb.pop().expect("rb");
    let mut rvo = om([("kiem".into(), pa_n)]);
    let ul = if rbw == "kiem" {
        rvo.get_mut("kiem").expect("k").extend(pb);
        vec!["kiem"]
    } else {
        rvo.insert(rbw.into(), pb);
        vec!["kiem", rbw]
    };
    let rv_st = wstate(&ul, rvo, 50, None);
    assert!(way::can_open(cat, &rv_st, gd, rbw, &[lb]).unwrap_err().0 == "rival_locked");
}
