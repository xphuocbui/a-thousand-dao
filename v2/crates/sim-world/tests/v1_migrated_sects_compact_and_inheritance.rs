//! Wave 15 v1->v2 migrated `M12` (all 8 v1 suites across 4 pillars): P1 Compact Keeper/Bankruptcy;
//! P2 Admission/Thien Xu/Archetypes/Rule 28/Pavilion/Celibacy; P3 Inheritance/Ripple/Clan; P4 GPs.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, IdKey, ItemId, OrdMap, PersonId, SectId, gmath};
use sim_data::{DataVal, FsAssetSource, GameData, PersonRecord, SectRecord};
use sim_rules::character::stat_sheet::{ModKind, ModSource, StatSheet};
use sim_rules::crafting::{alchemy, formations, refinery};
use sim_rules::cultivation::{attempt, cong_phap, cong_phap_progress, rules as cult};
use sim_rules::interaction_rules::{HaggleOptions, attitude_band, haggle_prices};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_world::sects::{economy as seco, members, politics, succession as succ, wars};
use sim_world::{demographics as demo, economy as econ, provinces as prov, ties};
use std::{path::PathBuf, sync::OnceLock};

type Seco = seco::SectEconomyConfig;
macro_rules! fj {
    ($($t:tt)*) => { ok(serde_json::from_value(json!($($t)*)).ok()) };
}

fn ok<T>(o: Option<T>) -> T {
    o.unwrap_or_else(|| unreachable!())
}
fn gd() -> &'static GameData {
    static CACHE: OnceLock<GameData> = OnceLock::new();
    CACHE.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let data = ok(GameData::load(&FsAssetSource::new(dir, None)).ok());
        econ::init_economy_from_gd(&data);
        prov::init_province_configs_from_gd(&data);
        seco::init_sect_economy_from_gd(&data);
        data
    })
}

fn id<T: IdKey>(n: u32) -> T {
    ok(T::from_raw(n))
}
fn okf(a: f64, b: f64) -> bool {
    (a - b).abs() < 1e-6
}
fn sbal(db: &WorldDb, s: SectId) -> f64 {
    db.ledger.balance(&Holder::Sect(s))
}
fn sect(db: &WorldDb, s: SectId) -> &SectRecord {
    ok(db.sects.get(s))
}
fn sect_m(db: &mut WorldDb, s: SectId) -> &mut SectRecord {
    ok(db.sects.get_mut(s))
}
fn per(db: &WorldDb, p: PersonId) -> &PersonRecord {
    ok(db.people.get(p))
}
fn per_m(db: &mut WorldDb, p: PersonId) -> &mut PersonRecord {
    ok(db.people.get_mut(p))
}
fn pin(db: &mut WorldDb, a: PersonId, b: PersonId) -> bool {
    ties::ties_pin::pin_dao_lu_full(db, a, b, 4800, false, true, false)
}
fn lc_j(e: &[(&str, f64)], v: &[(&str, f64)]) -> Value {
    let m = |xs: &[(&str, f64)]| -> OrdMap<String, f64> {
        xs.iter().map(|&(k, x)| (k.into(), x)).collect()
    };
    json!({"elements": m(e), "variants": m(v), "road": {}})
}
fn mk_s(e: &Seco, n: u32, lv: [i64; 4], k: &str, al: &str, st: &str) -> SectRecord {
    let mut inv = serde_json::Map::new();
    for (i, &t) in seco::SECT_TRACKS.iter().enumerate() {
        inv.insert(t.into(), json!(seco::total_cost(e, t, lv[i] as f64)));
    }
    fj!({"id": format!("s{n}"), "key": format!("sect_{n}"), "name": format!("S{n}"), "kind": k, "alignment": al, "status": "active", "state": st, "invested": inv, "levels": {"holdings": lv[0], "institutions": lv[1], "military": lv[2], "trade": lv[3]}, "dials": {"tax": 2, "expansion": 3, "openness": 2, "war_readiness": 4, "recruitment": 2}, "relation": {}, "attitude": {}, "grudge": {}, "wars": [], "region_id": format!("r{n}"), "regions": [format!("r{n}")], "hq_place_id": format!("l{n}")})
}
fn mk_p(db: &mut WorldDb, n: u32, r: i64, st: i64) -> PersonId {
    let p: PersonId = id(n);
    db.upsert_person(p, fj!({"id": p.to_string(), "name": format!("P{n}"), "gender": if n.is_multiple_of(2) { "female" } else { "male" }, "alive": true, "age": 26.0, "realm_index": r, "stage": st, "level": r * 10 + 1, "level_peak": r * 10 + 1, "location_id": "l1", "home_id": "l1", "power": 100.0 + (r as f64) * 200.0}));
    p
}
fn add_mem(db: &mut WorldDb, n: u32, s: SectId, r: i64, st: i64, rk: &str, pw: f64) -> PersonId {
    let p = mk_p(db, n, r, st);
    ok(db.set_person_sect(p, Some(s)).ok());
    let rec = per_m(db, p);
    (rec.sect_rank, rec.power) = (Some(rk.into()), Some(pw));
    let sr = sect_m(db, s);
    sr.members.push(p.to_string());
    sr.leader_id = (rk == "tong_chu")
        .then(|| p.to_string())
        .or(sr.leader_id.take());
    p
}
fn mk_gp(pl: &str, pv: &str, k: &str, stg: i64, rf: i64, st: &str) -> sim_data::GreatProjectRecord {
    fj!({"id": pl, "place_id": pl, "province_id": pv, "kind": k, "stage": stg, "refinement": rf, "standing_state": st, "work_phase": "idle"})
}
fn put_gp(db: &mut WorldDb, pl: &str, pv: &str, k: &str, stg: i64, rf: i64) {
    db.great_projects
        .insert(pl.into(), mk_gp(pl, pv, k, stg, rf, "intact"));
}
fn seed_b(db: &mut WorldDb, sa: SectId, sb: SectId) {
    for (n, own, nb) in [(1_u32, sa, "v2"), (2, sb, "v1")] {
        let (r, v, l) = (format!("r{n}"), format!("v{n}"), format!("l{n}"));
        let o = own.to_string();
        let rg = fj!({"id": r, "name": r, "holder": o, "places": [l]});
        db.regions.insert_with_id(id(n), rg);
        db.provinces.insert_with_id(id(n), fj!({"id": v, "name": v, "region_id": r, "kind": "settlement", "seat_place": l, "seat_kind": "great_seat", "places": [l], "neighbours": [{"province": nb, "border": 2}], "population": 10.0, "production_total": 2000.0}));
        db.upsert_place(id(n), fj!({"id": l, "name": l, "kind": "great_seat", "region_id": r, "province_id": v, "holder": o, "sect_id": o, "market": true, "qi": {"shares": {"kim": 100.0}}}));
    }
}
fn put_mk(db: &mut WorldDb, s: &str, r: &str, pool: f64) {
    let f: OrdMap<String, Value> = fj!({"sect_id": s, "regions": {r: {"acc": 1.0, "d_r": {"herb1": 200.0}}}, "classes": {"herb1": {"p": 1.0, "s": 50000.0, "d": 500.0}}, "crafted": {"pill1": {"p": 1.0, "s": 50000.0, "d": 500.0}, "talisman1": {"p": 1.0, "s": 50000.0, "d": 500.0}}});
    let k = format!("mk:{s}");
    db.markets
        .insert(k.clone(), sim_data::MarketRecord { id: k, fields: f });
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey(s.into())), pool);
}
fn set_st(db: &mut WorldDb, s: SectId, p: PersonId, st: f64, cp: f64) {
    let k = members::standing_key(s, p);
    db.standing.insert(k.clone(), fj!({"id": k, "sect": s.to_string(), "person": p.to_string(), "standing": st, "contribution": cp}));
}
fn die(db: &mut WorldDb, p: PersonId, k: Option<PersonId>, c: &str) -> Option<PersonId> {
    let req = demo::DeathRequest {
        person_id: p,
        cause: c,
        cause_key: c,
        killer: k,
        year: 1210,
        season: u32::from(k.is_some()),
        heir: None,
        next_player_id: None,
    };
    ok(demo::npc_death(db, &req).ok())
}

#[test]
fn m12_p1_compact_keeper_and_bankruptcy() {
    let (data, eco) = (gd(), Seco::from_game_data(gd()));
    let (s1, s2, s3, s4): (SectId, SectId, SectId, SectId) = (id(1), id(2), id(3), id(4));
    let mut ecfg = econ::economy_config_from_gd(data);
    let rate = econ::sect_econ_extra().compact_dues_rate;
    assert!(eco.collapse_seasons >= 1 && (0.001..=0.15).contains(&rate));
    let mut cdb = WorldDb::new();
    for (mult, exp) in [(1.0, 400.0), (1.5, 600.0), (0.0, 40.0)] {
        let mut s = mk_s(&eco, 1, [6, 6, 6, 6], "great", "trung", "steady");
        s.capacity_mult = Some(mult);
        cdb.upsert_sect(s1, s);
        let cap = demo::sect_effective_capacity(&eco, &cdb, s1, sect(&cdb, s1));
        assert!(okf(cap, exp));
    }
    let run_up = |lv: [i64; 4], st: &str| -> [i32; 4] {
        let mut db = WorldDb::new();
        let mut r = mk_s(&eco, 1, lv, "great", "chinh", st);
        r.strained_for = (st == "collapsing").then(|| json!(eco.collapse_seasons));
        db.upsert_sect(s1, r);
        db.ledger.seed_balance(&Holder::Sect(s1), 100_000.0);
        for _ in 0..eco.unpaid_seasons_to_fall {
            let _ = seco::season_upkeep_and_tribute(&eco, &mut db, 0.0);
        }
        seco::SECT_TRACKS.map(|t| seco::level_field_of(sect(&db, s1), t))
    };
    assert!(run_up([6, 6, 8, 6], "collapsing").iter().sum::<i32>() == 25);
    assert!(run_up([6, 6, 8, 6], "strained") == [6, 6, 8, 6]);
    assert!(run_up([0, 0, 0, 0], "collapsing") == [0, 0, 0, 0]);
    let build_pair = |ck: bool, st_a: &str| {
        let mut db = WorldDb::new();
        let mut sa = mk_s(&eco, 1, [6, 6, 8, 6], "great", "trung", st_a);
        sa.doctrine = ck.then(|| json!("compact_keeper"));
        sa.strained_for = (st_a == "collapsing").then(|| json!(eco.collapse_seasons));
        sa.relation = Some(json!({"s2": "feud"}));
        (sa.attitude, sa.grudge) = (Some(json!({"s2": -50.0})), Some(json!({"s2": -80.0})));
        let mut sb = mk_s(&eco, 2, [4, 4, 2, 4], "great", "ma", "steady");
        (sb.relation, sb.attitude) = (Some(json!({"s1": "feud"})), Some(json!({"s1": -50.0})));
        db.upsert_sect(s1, sa);
        db.upsert_sect(s2, sb);
        seed_b(&mut db, s1, s2);
        add_mem(&mut db, 1, s1, 3, 0, "tong_chu", 900.0);
        add_mem(&mut db, 2, s2, 2, 0, "tong_chu", 700.0);
        let bad = matches!(st_a, "strained" | "collapsing");
        let tr = if bad { 10.0 } else { 100_000.0 };
        let sp = if bad { 500.0 } else { 100.0 };
        db.ledger.seed_balance(&Holder::Sect(s1), tr);
        db.ledger.seed_balance(&Holder::Sect(s2), 50_000.0);
        db.ledger.set_stipends_by_sect(fj!({"s1": sp, "s2": 100.0}));
        let ca = [(s1, [0usize, 0, 0, 10, 0]), (s2, [5, 0, 0, 0, 0])];
        (db, ca.into_iter().collect())
    };
    let s3c = politics::S3Config::default();
    let run_s3 = |d: &mut WorldDb, c: &OrdMap<SectId, [usize; 5]>, sd: u64| {
        let _ = politics::run_s3_sects(d, &s3c, c, 1210, 1, sd, &mut GodotPcg32::from_seed(sd));
    };
    let (mut db_ck, cnt) = build_pair(true, "thriving");
    let (mut db_nm, _) = build_pair(false, "thriving");
    for dx in [&mut db_ck, &mut db_nm] {
        let sc = sect_m(dx, s1);
        (sc.attitude, sc.grudge) = (Some(json!({"s2": 0.0})), Some(json!({"s2": -20.0})));
        run_s3(dx, &cnt, 7);
    }
    let att = |d: &WorldDb| sect(d, s1).attitude.as_ref().unwrap()["s2"].as_f64();
    let exp = sect(&db_ck, s1).dials.as_ref().unwrap()["expansion"].as_i64();
    assert!(exp <= Some(1) && att(&db_ck) < Some(0.0) && att(&db_ck) > att(&db_nm));
    let mut steady_war = false;
    for sd in 1..=40_u64 {
        let war = |ck, st| {
            let (mut d, c) = build_pair(ck, st);
            run_s3(&mut d, &c, sd);
            sect(&d, s1).wars.as_ref().unwrap() != &json!([])
        };
        steady_war |= war(false, "steady");
        assert!(!war(true, "thriving") && !war(false, "strained") && !war(false, "collapsing"));
    }
    assert!(steady_war);
    let mut db = WorldDb::new();
    let mut sd_in = |n, k, st, tr, ck: bool| {
        let mut s = mk_s(&eco, n, [0, 0, 0, 0], k, "chinh", st);
        (s.doctrine, s.auction_fee_income) = (ck.then(|| json!("compact_keeper")), Some(10_000.0));
        db.upsert_sect(id(n), s);
        db.ledger.seed_balance(&Holder::Sect(id(n)), tr);
    };
    sd_in(1, "great", "steady", 1e4, true);
    sd_in(2, "great", "thriving", 5e4, false);
    sd_in(3, "great", "collapsing", 2e4, false);
    sd_in(4, "minor", "thriving", 2e4, false);
    put_mk(&mut db, "s1", "r1", 50_000.0);
    ecfg.money.inv_frac = 0.0;
    let b = |x: &WorldDb| [s1, s2, s3, s4].map(|s| sbal(x, s));
    let (g0, b0) = (db.ledger_gap(), b(&db));
    let _ = econ::try_s7a_money(&mut db, &ecfg, 1210, 1, None).expect("try_s7a_money");
    let (dues, b1) = (gmath::round(10_000.0 * rate), b(&db));
    assert!(okf(b1[0] - b0[0], dues) && okf(b0[1] - b1[1], dues));
    assert!(okf(b1[2], b0[2]) && okf(b1[3], b0[3]) && okf(db.ledger_gap(), g0));
    seed_b(&mut db, s1, s2);
    sect_m(&mut db, s2).compact_breach = Some(3.0);
    let mil0 = seco::level_field_of(sect(&db, s2), "military");
    let (t1, t2) = (sbal(&db, s1), sbal(&db, s2));
    let wr = wars::WarRecord {
        attacker: s1,
        defender: s2,
        goal: "compact_enforce".into(),
        target_region: Some("r2".into()),
        warscore: 32,
        goal_threshold: 32,
        started_year: 1210,
        started_season: 0,
    };
    wars::open_war(&mut db, &wr);
    let fell = wars::conclude_war(&mut db, s1, s2, 1210, 1).unwrap();
    assert!(!fell && db.regions.get(id(2)).unwrap().holder.as_ref().unwrap() == "s2");
    assert!(sect(&db, s1).relation.as_ref().unwrap()["s2"] == "truce");
    let fine = gmath::floor(t2 * 0.20 + 0.5);
    let s2r = sect(&db, s2);
    assert!(seco::level_field_of(s2r, "military") == mil0 && s2r.compact_breach == Some(0.0));
    let (d1, d2) = (sbal(&db, s1) - t1, t2 - sbal(&db, s2));
    assert!(okf(d1, fine) && okf(d2, fine) && okf(db.ledger_gap(), g0));
}

#[test]
fn m12_p2_f20_rule20c_f21_thien_xu_and_archetypes() {
    use demo::admission as adm;
    let (data, eco) = (gd(), Seco::from_game_data(gd()));
    let cfg = adm::AdmissionConfig::from_game_data(data);
    let cand = |lc: Value| -> PersonRecord { fj!({"linh_can": lc}) };
    let lean = |k: &str, els: &[&str]| {
        let mut s = mk_s(&eco, 1, [3, 3, 3, 3], "great", "chinh", "steady");
        s.key = k.into();
        s.lineage_elements = els.iter().map(|x| (*x).into()).collect();
        s
    };
    let s_loi = lean("loi_s", &["loi"]);
    let s_bt = lean("bang_tam", &["bang"]);
    let s_fr = lean("fr", &[]);
    assert!(adm::is_no_lean(&s_fr) && !adm::is_no_lean(&s_loi));
    assert!(adm::elements_of(&s_loi) == ["loi"]);
    let p_loi = cand(lc_j(&[], &[("loi", 52.0)]));
    let p_hoa = cand(lc_j(&[("hoa", 70.0)], &[]));
    let p_kim = cand(lc_j(&[("kim", 60.0)], &[]));
    assert!(adm::admits_outer(&cfg, &s_loi, &p_loi) && adm::admits_head(&cfg, &s_loi, &p_loi));
    assert!(adm::admits_core(&cfg, &s_loi, &p_loi, None, 45.0));
    assert!(!adm::admits_outer(&cfg, &s_loi, &p_kim));
    assert!(!adm::refusal_reason(&cfg, &s_loi, &p_kim, "ngoai_mon").is_empty());
    let reg = "ngoai_mon noi_mon chan_truyen chap_su truong_lao tong_chu";
    let bt_rk = |rk| adm::admits_for_rank(&cfg, &s_bt, &p_hoa, rk);
    assert!(reg.split(' ').all(|r| !bt_rk(r)) && bt_rk("khach_khanh") && bt_rk("tap_dich"));
    assert!(adm::admits_outer(&cfg, &s_fr, &p_kim) && adm::admits_head(&cfg, &s_fr, &p_kim));
    let sc_l = adm::candidate_score(&cfg, &s_loi, &p_loi, false, false);
    assert!(sc_l > adm::candidate_score(&cfg, &s_fr, &p_kim, false, false));
    let (mut sects, mut claims) = (Vec::new(), OrdMap::new());
    for (i, e) in ["kim", "thuy", "hoa", "loi", ""].iter().enumerate() {
        let es = if e.is_empty() {
            &[][..]
        } else {
            std::slice::from_ref(e)
        };
        let mut s = lean(if e.is_empty() { "sf" } else { e }, es);
        s.id = format!("s{}", i + 1);
        let x: SectId = id((i + 1) as u32);
        sects.push((x, s));
        claims.insert(x, 2_usize);
    }
    let s_refs: Vec<(SectId, &SectRecord)> = sects.iter().map(|(x, s)| (*x, s)).collect();
    let (mut rng, mut filled) = (GodotPcg32::from_seed(42), [0usize; 5]);
    let elems = ["kim", "moc", "thuy", "hoa", "tho"];
    let p_var = cand(lc_j(&[], &[("loi", 55.0)]));
    let mk_c = |e| cand(lc_j(&[(e, 55.0)], &[]));
    for _ in 0..1_000 {
        let mut recs = Vec::with_capacity(12);
        for c in 1..=12_u32 {
            let e = elems[(rng.randi() as usize) % 5];
            let rec = if rng.randf() < 0.18 {
                p_var.clone()
            } else {
                mk_c(e)
            };
            recs.push((id::<PersonId>(c), rec));
        }
        let c_refs: Vec<(PersonId, &PersonRecord)> = recs.iter().map(|(x, p)| (*x, p)).collect();
        let alloc = adm::allocate_claims(&cfg, &s_refs, &claims, &c_refs);
        for (s_id, cl) in alloc.admitted.iter() {
            let idx = (s_id.get() - 1) as usize;
            filled[idx] += cl.len();
            let sr = &sects[idx].1;
            assert!(
                cl.iter()
                    .all(|&p| adm::admits_outer(&cfg, sr, &recs[p.get() as usize - 1].1))
            );
        }
    }
    assert!(filled.iter().all(|&c| c >= 200));
    let tx_tpl = data.sects.get_by_key("thien_xu").expect("thien_xu");
    let s_fn = |v: &DataVal| v.as_str().map(str::to_owned);
    let ls = |k: &str| tx_tpl.extra.get(k).and_then(DataVal::as_list).unwrap();
    let mut tx = mk_s(&eco, 9, [4, 4, 4, 4], "great", "trung", "steady");
    tx.key = "thien_xu".into();
    tx.lineage_elements = ls("lineage_elements").iter().filter_map(s_fn).collect();
    tx.accepted_variants = ls("accepted_variants").iter().filter_map(s_fn).collect();
    let av = &tx.accepted_variants;
    assert!(av.iter().any(|e| e == "quang") && av.iter().any(|e| e == "am"));
    let ok_tx = |v: &[(&str, f64)]| adm::admits_outer(&cfg, &tx, &cand(lc_j(&[], v)));
    assert!(ok_tx(&[("quang", 55.0)]) && ok_tx(&[("am", 55.0)]));
    assert!(ok_tx(&[("quang", 52.0), ("am", 52.0)]) && !ok_tx(&[("bang", 70.0)]));
    let tpls = &data.items_cong_phap.templates;
    let lad = "khoi_minh_quang_quyet:0 tinh_quang_xu_kinh:1 u_xu_anh_kinh:1 nhat_nguyet_phan_hanh_kinh:2 nhat_thuc_huyen_quang_kinh:3";
    for item in lad.split(' ') {
        let (tid, tr) = item.split_once(':').unwrap();
        let tpl = tpls.get_by_key(tid).expect("ladder");
        assert!(tpl.tier == tr.parse::<u32>().unwrap() && tpl.abilities.len() >= 2);
        for ab in &tpl.abilities {
            let aid = ab.get("ability_id").and_then(DataVal::as_str).unwrap();
            assert!(data.combat_arts.get_by_key(aid).is_some());
        }
    }
    let archs = &data.sects_members.sect_archetypes;
    let hk = succ::SuccessionConfig::from_game_data(data).hereditary_kin_bonus;
    let has = |k: &str| members::sect_archetype_from_gd(data, k).is_some();
    assert!(archs.len() >= 12 && hk == 1 && archs.iter().all(|(k, _)| has(k)));
}

#[test]
fn m12_p2_enforcement_rule28_levers_pavilion_and_celibacy() {
    let (d, eco) = (gd(), Seco::from_game_data(gd()));
    let (s1, s2): (SectId, SectId) = (id(1), id(2));
    let mcfg = members::MembersConfig::from_game_data(d);
    let scfg = succ::SuccessionConfig::from_game_data(d);
    let mut db = WorldDb::new();
    let mut tx = mk_s(&eco, 1, [4, 5, 4, 4], "great", "trung", "thriving");
    (tx.key, tx.doctrine) = ("thien_xu".into(), Some(json!("compact_keeper")));
    tx.lineage_elements = vec!["tho".into(), "kim".into()];
    let mut foe = mk_s(&eco, 2, [3, 3, 4, 3], "great", "ma", "steady");
    foe.key = "thinh_vu".into();
    db.upsert_sect(s1, tx);
    db.upsert_sect(s2, foe);
    seed_b(&mut db, s1, s2);
    let head = add_mem(&mut db, 1, s1, 3, 2, "tong_chu", 900.0);
    let eld = add_mem(&mut db, 2, s1, 3, 0, "truong_lao", 800.0);
    let pl = add_mem(&mut db, 3, s1, 3, 1, "truong_lao", 500.0);
    let e2 = add_mem(&mut db, 4, s1, 3, 0, "truong_lao", 700.0);
    for p in [head, eld, pl, e2] {
        per_m(&mut db, p).linh_can = Some(lc_j(&[("tho", 65.0), ("kim", 60.0)], &[]));
    }
    per_m(&mut db, pl).is_player = true;
    db.ledger.set_player_id_raw(Some(pl));
    db.ledger.seed_balance(&Holder::Player, 30_000.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 50_000.0);
    econ::s1_begin_season(&mut db, 1200, 0, 4800);
    let _ = members::change_standing(&mut db, s1, pl, -30.0, 5_000.0);
    let sk = members::standing_key(s1, pl);
    let sx = &db.standing.get(&sk).unwrap().extras;
    assert!(sx.get("enforcement_warning") == Some(&json!(true)));
    assert!(members::leave_sect(&mut db, s1, pl, false).unwrap().ok);
    let ex = &mut db.standing.get_mut(&sk).unwrap().extras;
    ex.insert("expelled_from_sect".into(), json!(true));
    ex.insert("expulsion_season".into(), json!(4800));
    let j = |x: &mut WorldDb| members::join_sect_with_cfg(x, &mcfg, s1, pl, "ngoai_mon").unwrap();
    let atn = |x: &mut WorldDb, f| members::atone_sect_expulsion_with_gd(x, Some(d), s1, pl, f);
    let buy = members::buy_sect_item(&mut db, s1, pl, 100.0, 10.0).unwrap();
    assert!(j(&mut db).code == "expelled" && buy.code == "expelled");
    assert!(atn(&mut db, 4_000.0).unwrap().code == "cooldown");
    econ::s1_begin_season(&mut db, 1202, 0, 4808);
    assert!(atn(&mut db, 500.0).unwrap().code == "insufficient_fine");
    let (tr0, g0) = (sbal(&db, s1), db.ledger_gap());
    assert!(atn(&mut db, 4_000.0).unwrap().ok && j(&mut db).ok);
    assert!(okf(sbal(&db, s1) - tr0, 4_000.0) && okf(db.ledger_gap(), g0));
    assert!(
        members::promote_member(&mut db, s1, pl, "noi_mon", 1, 400.0, 0.0)
            .unwrap()
            .ok
    );
    let _ = members::change_standing(&mut db, s1, pl, 100.0, 3_000.0);
    let pr2 = members::promote_member(&mut db, s1, pl, "truong_lao", 2, 1_000.0, 40.0).unwrap();
    assert!(pr2.ok && succ::canonical_ladder_rank("chan_truyen") == "noi_mon");
    db.set_person_alive(head, false).unwrap();
    let pk = succ::force_succession_with_cfg(&mut db, s1, None, "leader_death", 1202, 0, &scfg);
    assert!(pk.unwrap() == Some(eld));
    let opp = sect(&db, s1).extras.get("pending_head_succession").unwrap();
    assert!(opp["status"] == "open" && opp["expires_season"] == 4812);
    let clm = |x: &mut WorldDb| succ::claim_sect_succession_with_cfg(x, s1, pl, 1204, 0, &scfg);
    assert!(clm(&mut db).unwrap().code == "seat_occupied");
    let saved = sect_m(&mut db, s1).leader_id.take();
    assert!(clm(&mut db).unwrap().code == "expired");
    sect_m(&mut db, s1).leader_id = saved;
    set_st(&mut db, s1, pl, 75.0, 5_000.0);
    let chl = |x: &mut WorldDb, y, s| succ::challenge_sect_head_with_cfg(x, s1, pl, y, s, &scfg);
    assert!(chl(&mut db, 1202, 0).unwrap().code == "lost_challenge");
    assert!(chl(&mut db, 1202, 2).unwrap().code == "cooldown");
    let st_r = db.standing.get(&sk).unwrap();
    assert!(okf(st_r.contribution, 4_250.0) && okf(st_r.standing, 65.0));
    per_m(&mut db, pl).power = Some(1_200.0);
    assert!(chl(&mut db, 1203, 2).unwrap().ok && sect(&db, s1).leader_id.as_deref() == Some("p3"));
    assert!(per(&db, eld).authored_rank.as_deref() == Some("retired_head"));
    assert!(members::leave_sect(&mut db, s1, pl, true).unwrap().ok);
    assert!(sect(&db, s1).leader_id.as_deref() == Some("p4"));
    let lev = members::apply_sect_lever_at(&mut db, s1, "expansion", 1, 4814).unwrap();
    let s1_r = sect(&db, s1).clone();
    assert!(lev.ok && s1_r.dials.as_ref().unwrap()["expansion"] == 1);
    assert!(s1_r.extras.contains_key("dial_bias"));
    let rly = wars::DiplomacyAction::RallyWarBanner;
    let g = wars::diplomacy_action_gated_with_gd(&mut db, Some(d), s1, s2, e2, rly, 4814);
    assert!(!g && !seco::treasury_stock_for(&s1_r, 4814, d, &db).is_empty());
    let cp_list = d.sects_teaching.cong_phap.get("thien_xu").unwrap();
    let mid = cp_list[0].get("id").and_then(DataVal::as_str).unwrap();
    let tm = members::pavilion_manual_terms(d, "thien_xu", mid).expect("terms");
    set_st(&mut db, s1, e2, 80.0, 5_000.0);
    let req = members::LearnManualReq {
        gd: Some(d),
        sect_id: s1,
        person_id: e2,
        tech_id: mid,
        cost_contrib: tm.contrib_cost,
        required_rank: Some(&tm.req_rank),
        required_standing: Some(tm.req_standing),
        realm_min: None,
    };
    assert!(tm.contrib_cost > 0.0 && members::learn_sect_manual_checked(&mut db, &req).ok);
    for (i, pol) in ["celibate_strict", "celibate_elders", "open"]
        .iter()
        .enumerate()
    {
        let n = 10 + i as u32;
        let mut s = mk_s(&eco, n, [2, 2, 2, 2], "minor", "chinh", "steady");
        s.marriage_policy = Some(json!(pol));
        db.upsert_sect(id(n), s);
    }
    let nun = add_mem(&mut db, 40, id(10), 2, 0, "ngoai_mon", 300.0);
    let ec = add_mem(&mut db, 41, id(11), 2, 0, "truong_lao", 300.0);
    let dc = add_mem(&mut db, 42, id(11), 2, 0, "ngoai_mon", 300.0);
    let aop = add_mem(&mut db, 43, id(12), 2, 0, "truong_lao", 300.0);
    let qj = add_mem(&mut db, 44, id(12), 2, 0, "ngoai_mon", 300.0);
    let oth = mk_p(&mut db, 45, 2, 0);
    assert!(!pin(&mut db, nun, aop) && !pin(&mut db, ec, aop) && pin(&mut db, dc, qj));
    assert!(per(&db, qj).marital_status.as_deref() == Some("married"));
    let mut opt = ties::ties_pin::DaoLuOpts {
        authored: true,
        ..Default::default()
    };
    assert!(!ties::ties_pin::pin_dao_lu_ex(&mut db, nun, oth, 4820, opt));
    opt.allow_vow_break = true;
    assert!(ties::ties_pin::pin_dao_lu_ex(&mut db, nun, oth, 4820, opt));
}

#[test]
fn m12_p3_inheritance_bereavement_ripple_and_hereditary_clan() {
    let (data, eco) = (gd(), Seco::from_game_data(gd()));
    let (s1, s2): (SectId, SectId) = (id(1), id(2));
    let scfg = succ::SuccessionConfig::from_game_data(data);
    let mut db = WorldDb::new();
    db.upsert_sect(s1, mk_s(&eco, 1, [3, 3, 3, 3], "minor", "chinh", "steady"));
    seed_b(&mut db, s1, s2);
    let mk_it = |d: &mut WorldDb, n: u32, own: PersonId, bnd: bool| -> ItemId {
        let i: ItemId = id(n);
        d.upsert_item(i, fj!({"id": i.to_string(), "kind": "artifact", "tier": 1, "owner_id": own.to_string(), "bound": bnd, "value": 100.0}));
        i
    };
    let duel = |x: &mut WorldDb, p| die(x, p, None, "duel");
    let kin = |x: &mut WorldDb, a, b| ties::add_pinned(x, a, b, "kin", 4800);
    let (d1, sp) = (mk_p(&mut db, 1, 2, 0), mk_p(&mut db, 2, 1, 0));
    let (klo, khi) = (mk_p(&mut db, 3, 1, 0), mk_p(&mut db, 4, 3, 0));
    let (dlo, dhi) = (mk_p(&mut db, 5, 1, 0), mk_p(&mut db, 6, 3, 0));
    let mst = mk_p(&mut db, 7, 3, 0);
    db.set_person_sect(d1, Some(s1)).unwrap();
    db.set_person_sect(mst, Some(s1)).unwrap();
    assert!(pin(&mut db, d1, sp) && kin(&mut db, d1, khi));
    let (iu, ib) = (mk_it(&mut db, 1, d1, false), mk_it(&mut db, 2, d1, true));
    assert!(duel(&mut db, d1) == Some(sp));
    let rb = db.items.get(ib).unwrap();
    assert!(db.items.get(iu).unwrap().owner_id.as_deref() == Some("p2"));
    assert!(rb.lost == Some(true) && rb.owner_id.as_deref() == Some("l1"));
    let (d2, d3) = (mk_p(&mut db, 10, 2, 0), mk_p(&mut db, 13, 2, 0));
    assert!(kin(&mut db, d2, klo) && kin(&mut db, d2, khi) && duel(&mut db, d2) == Some(khi));
    let (dp, ch) = (mk_p(&mut db, 11, 1, 0), mk_p(&mut db, 12, 0, 0));
    per_m(&mut db, ch).parent_id = Some(dp.to_string());
    assert!(duel(&mut db, dp) == Some(ch));
    db.set_person_sect(d3, Some(s1)).unwrap();
    per_m(&mut db, dlo).master_id = Some(d3.to_string());
    per_m(&mut db, dhi).master_id = Some(d3.to_string());
    assert!(duel(&mut db, d3) == Some(dhi));
    let (d4, d5) = (mk_p(&mut db, 14, 1, 0), mk_p(&mut db, 15, 1, 0));
    per_m(&mut db, d4).master_id = Some(mst.to_string());
    db.set_person_sect(d5, Some(s1)).unwrap();
    assert!(duel(&mut db, d4) == Some(mst) && duel(&mut db, d5).is_some());
    let loner = mk_p(&mut db, 16, 0, 0);
    let (im, ilb) = (
        mk_it(&mut db, 3, loner, false),
        mk_it(&mut db, 4, loner, true),
    );
    assert!(duel(&mut db, loner).is_none());
    let rlb = db.items.get(ilb).unwrap();
    assert!(db.items.get(im).is_none() && rlb.lost == Some(true));
    assert!(rlb.owner_id.as_deref() == Some("l1"));
    let mut db2 = WorldDb::new();
    db2.upsert_sect(s1, mk_s(&eco, 1, [2, 2, 2, 2], "minor", "chinh", "steady"));
    let lp = add_mem(&mut db2, 20, s1, 2, 0, "tong_chu", 500.0);
    let _eld = add_mem(&mut db2, 21, s1, 2, 0, "truong_lao", 500.0);
    let (sp1, vic) = (mk_p(&mut db2, 22, 1, 0), mk_p(&mut db2, 23, 1, 0));
    let (klr, kin_v) = (mk_p(&mut db2, 24, 3, 0), mk_p(&mut db2, 25, 2, 0));
    assert!(pin(&mut db2, lp, sp1) && ties::dao_lu_of(&db2, lp) == Some(sp1));
    let _ = demo::old_age_death(&mut db2, lp, 1210, 0, None, None).unwrap();
    let r1 = per(&db2, sp1);
    let nt = r1.npc_traits.as_ref().unwrap();
    let gr = nt.gained.iter().any(|g| g.id == "grieving");
    let mw = r1.marital_status.as_deref() == Some("widowed_open");
    assert!(gr && sect(&db2, s1).leader_id.as_deref() == Some("p21"));
    assert!(mw && r1.extras.contains_key("mourning_until") && kin(&mut db2, vic, kin_v));
    let _ = die(&mut db2, vic, Some(klr), "murder");
    let tcfg = ties::TiesConfig::default();
    let _ = ties::run_s8b_ties(&mut db2, &tcfg, 4841);
    let em = ties::enmity_value(&tcfg, &db2, kin_v, klr, 4841);
    assert!(em < 0.0 && attitude_band(-60, None) == "hostile");
    let mut db3 = WorldDb::new();
    for (i, pol) in ["hereditary_clan", "open"].iter().enumerate() {
        let n = 1 + i as u32;
        let mut s = mk_s(&eco, n, [3, 3, 3, 3], "minor", "chinh", "steady");
        (s.marriage_policy, s.lineage_elements) = (Some(json!(pol)), vec!["hoa".into()]);
        db3.upsert_sect(id(n), s);
    }
    let add_h = |dx: &mut WorldDb, n: u32, s: SectId, r: i64| -> PersonId {
        let p = add_mem(dx, n, s, r, 0, "truong_lao", 500.0);
        per_m(dx, p).linh_can = Some(lc_j(&[("hoa", 70.0)], &[]));
        p
    };
    let pick = |d: &WorldDb, s, h| succ::pick_successor_with_cfg(d, s, Some(h), &scfg);
    let (h1, k1) = (add_h(&mut db3, 30, s1, 3), add_h(&mut db3, 31, s1, 2));
    let (o1, spnb) = (add_h(&mut db3, 32, s1, 3), add_h(&mut db3, 33, s1, 2));
    per_m(&mut db3, k1).parent_id = Some(h1.to_string());
    assert!(pin(&mut db3, h1, spnb) && pick(&db3, s1, h1) == Some(k1));
    per_m(&mut db3, o1).realm_index = 4;
    assert!(pick(&db3, s1, h1) == Some(o1));
    per_m(&mut db3, o1).realm_index = 3;
    per_m(&mut db3, k1).linh_can = Some(lc_j(&[("thuy", 70.0)], &[]));
    assert!(pick(&db3, s1, h1) == Some(o1));
    db3.set_person_alive(k1, false).unwrap();
    assert!(pick(&db3, s1, h1) == Some(o1));
    let [h2, k2, o2] = [(34, 3), (35, 2), (36, 3)].map(|(n, r)| add_h(&mut db3, n, s2, r));
    per_m(&mut db3, k2).parent_id = Some(h2.to_string());
    assert!(pick(&db3, s2, h2) == Some(o2));
}

#[test]
fn m12_p4_great_projects_f4_ten_wonders_and_perks() {
    use prov::great_projects as gp;
    let (data, eco) = (gd(), Seco::from_game_data(gd()));
    let (s1, s2): (SectId, SectId) = (id(1), id(2));
    let ecfg = econ::economy_config_from_gd(data);
    let mut db = WorldDb::new();
    db.upsert_sect(s1, mk_s(&eco, 1, [4, 4, 4, 4], "great", "chinh", "steady"));
    db.upsert_sect(s2, mk_s(&eco, 2, [4, 4, 4, 4], "great", "ma", "steady"));
    seed_b(&mut db, s1, s2);
    put_mk(&mut db, "s1", "r1", 500_000.0);
    let st_of = |stg, st| {
        let g = mk_gp("l1", "v1", "tu_linh_dai_tran", stg, 0, st);
        (gp::effective_stage(&g), gp::is_gp_complete_active(&g))
    };
    assert!(st_of(5, "intact") == (5, true) && st_of(5, "damaged") == (4, false));
    assert!(st_of(5, "unpaid") == (0, false) && st_of(0, "unbuilt") == (0, false));
    let hr = gp::h_red(1001.0, 0.25);
    assert!(okf(gp::h_red(1.0, 0.25), 0.8) && hr > 0.0 && hr < gp::h_red(6.0, 0.25));
    let ko = &data.great_projects.kind_order;
    let kd = |k: &str| gp::project_kind_def(data, k).is_some();
    let ms_ok = |k: &str| (2..=5).contains(&gp::max_stages_for_kind(data, k));
    assert!(ko.len() == 10 && ko.iter().all(|k| kd(k) && ms_ok(k)));
    let b4 = |k, s| gp::project_per_stage_bonus(data, &mk_gp("l1", "v1", k, 4, 0, "intact"), s);
    assert!(b4("thien_the", "terrain_cost_c") > 0.0 && b4("hai_de", "port_speed_c") > 0.0);
    let cids = [(214_u32, "l1".into())].into_iter().collect();
    let keys = [("bang_tam".into(), s1)].into_iter().collect();
    assert!(gp::init_starting_projects(data, &mut db, &cids, &keys) == 1);
    let gs = db.great_projects.get("l1").unwrap();
    let jv = gs.extras.get("custom_name_en").and_then(Value::as_str);
    assert!(gs.custom_name_en.as_deref().or(jv) == Some("Jade Vessel Grand Array"));
    let (vip, out) = (mk_p(&mut db, 1, 2, 0), mk_p(&mut db, 2, 2, 0));
    db.set_person_sect(vip, Some(s1)).unwrap();
    let rec_ok = mk_gp("l1", "v1", "dan_lo", 3, 0, gp::STANDING_INTACT);
    let fee = |d: &WorldDb, p| gp::compute_gp_use_fee(d, Some(data), &rec_ok, p);
    assert!(gp::check_gp_access(&db, &rec_ok, vip).is_ok() && fee(&db, vip) == 0);
    assert!(fee(&db, out) > 0);
    set_st(&mut db, s1, out, 80.0, 0.0);
    assert!(fee(&db, out) == 0);
    set_st(&mut db, s1, out, -35.0, 0.0);
    assert!(gp::check_gp_access(&db, &rec_ok, out) == Err("hostile_or_war"));
    db.great_projects.insert("l1".into(), fj!({"id": "l1", "place_id": "l1", "province_id": "v1", "kind": "tu_linh_dai_tran", "stage": 1, "standing_state": "intact", "founder_sect_id": "s1", "work_phase": "funding", "work_mode": "stage", "pool_lt": 6000.0, "target_cost": 20000.0, "player_pledged_stage": 2}));
    db.great_projects.insert("l2".into(), fj!({"id": "l2", "place_id": "l2", "province_id": "v1", "kind": "thuong_hoi_quan", "stage": 1, "standing_state": "intact", "founder_sect_id": "s1", "work_phase": "funding", "work_mode": "stage", "pool_lt": 4500.0, "target_cost": 15000.0}));
    gp::on_holder_changed(&mut db, "v1", "s1", "s2", true);
    let p1 = db.great_projects.get("l1").unwrap();
    let p2 = db.great_projects.get("l2").unwrap();
    assert!(p1.founder_sect_id.as_deref() == Some("s1") && p1.work_phase == "funding");
    assert!(p1.player_pledged_stage == 2 && p2.work_phase == "idle" && p2.pool_lt == 0.0);
    let fup = |lv: i64, mult: Option<f64>| {
        let flv = [("tu_linh".into(), lv)].into_iter().collect();
        let d = mult.map(|m| formations::TuLinhUpkeepDiscount {
            active: true,
            mult: m,
            min_upkeep: 1,
        });
        formations::upkeep_with_gp(data, &flv, 0.0, 5, 1.0, false, d)
    };
    assert!(fup(3, Some(0.5)) < fup(3, None) && fup(1, Some(0.001)) >= 1);
    db.upsert_place(id(10), fj!({"id": "l10", "kind": "mine", "region_id": "r2", "province_id": "v2", "holder": "s2", "site": {"resource": "tinh_thiet", "kind": "ore", "base_output": 100.0, "works_prod": 1.0, "reserve_max": 2000.0, "reserve": 1900.0, "worked": true}}));
    db.upsert_place(id(11), fj!({"id": "l11", "kind": "spirit_vein", "region_id": "r2", "province_id": "v2", "holder": "s2", "site": {"resource": "linh_thach", "kind": "linh_thach", "base_output": 100.0, "works_prod": 1.0, "reserve_max": 2000.0, "reserve": 1900.0, "worked": true}}));
    put_gp(&mut db, "l2", "v2", "linh_mach_cu", 3, 5);
    let _ = prov::map_production::s6_map_prod(&mut db, false, true);
    let rv = |n| db.places.get(id(n)).unwrap().site.as_ref().unwrap()["reserve"].as_f64();
    assert!(rv(10) > rv(11) && rv(10) < Some(1900.0) && rv(11) < Some(1900.0));
    put_gp(&mut db, "l2", "v2", "linh_dien", 3, 1);
    let (fl, eff) = (gp::province_flow_maps(&db), 3.0 + gmath::ln(2.0));
    assert!(okf(*fl.herb_out.get("v2").unwrap(), 150.0 * eff));
    let bl_m = gp::province_shock_mult(&db, "v2", "blight");
    assert!(okf(*fl.cap_b.get("v2").unwrap(), 0.04 * eff) && okf(bl_m, 1.0 / 1.80));
    db.provinces.get_mut(id(2)).unwrap().population = Some(50.0);
    let _ = prov::provinces_season::s6_provinces(&mut db, 1, 1210, "m12");
    let pop1 = db.provinces.get(id(2)).unwrap().population.unwrap();
    let _ = prov::provinces_season::s6_provinces(&mut db, 2, 1210, "m12");
    let pop2 = db.provinces.get(id(2)).unwrap().population.unwrap();
    assert!(pop1 > 0.0 && pop2 > 0.0 && (pop2 - pop1).abs() < 20.0);
    db.great_projects.clear();
    put_gp(&mut db, "l1", "v1", "ho_thanh_dai_tran", 4, 0);
    assert!(wars::war_defense_mult_for(&db, s1, Some("r1"), "conquest") > 1.0);
    put_gp(&mut db, "l1", "v1", "tinh_that", 2, 0);
    db.places.get_mut(id(1)).unwrap().density = Some(1.4);
    let sc_ok = prov::map_change::scar(&mut db, "l1", -0.36, &OrdMap::new(), 1205, 0, "battle");
    let (sm, den) = (
        gp::scar_mult(&db, "l1", 0.40),
        db.places.get(id(1)).unwrap().density.unwrap(),
    );
    assert!(sc_ok && okf(sm, 1.0 / 1.80) && okf(den, 1.4 - 0.36 / 1.80));
    db.places.get_mut(id(2)).unwrap().kind = Some("village".into());
    let bv = gp::effective_max_grade(&db, "l2");
    put_gp(&mut db, "l2", "v2", "tinh_that", 1, 0);
    assert!(gp::effective_max_grade(&db, "l2") == (bv + 1).min(5));
    let pb: PersonRecord = fj!({"id":"p99","tam_ma":50.0,"thien_phu":{"ngo_tinh":0.,"dao_tam":0.}});
    let mut sh = StatSheet::new(data, false, false);
    let ms = ModSource::with_kind("ev", "breakthrough_chance", 9.5, ModKind::QuestBoon);
    sh.add_mod(ms);
    let ex = |g| cult::breakthrough_extras_breakdown(&pb, data, &sh, 0, g);
    let (e0, e1) = (ex(0.0), ex(1.0));
    let de = e1.effective_extras_pp - e0.effective_extras_pp;
    let sk = cult::soft_knee_extras_pp(e1.raw_extras_pp, e1.ceiling_pp, 0.6);
    let bt = |g| cult::breakthrough_chance(&pb, data, &sh, 0, false, g).total;
    let bl = |m| attempt::backlash_chance(&pb, data, &sh, m).total;
    let gf = cult::gate_factor(data, 0);
    assert!(de > 0.0 && de < 1.0 && okf(e1.effective_extras_pp, sk));
    assert!(okf(bt(1.0) - bt(0.0), de / 100.0 * gf) && okf(bl(0.80) / bl(1.0), 0.80));
    let vp = per_m(&mut db, vip);
    (vp.is_player, vp.thien_phu) = (true, Some(fj!({"mi_luc": 100.0})));
    vp.extras.insert("buy_price_pct".into(), json!(-200.0));
    vp.extras.insert("sell_price_pct".into(), json!(200.0));
    db.ledger.set_player_id_raw(Some(vip));
    db.ledger.seed_balance(&Holder::Player, 100_000.0);
    set_st(&mut db, s1, vip, 100.0, 0.0);
    for rt in [0, 1, 3, 5, 20, 1000] {
        put_gp(&mut db, "l1", "v1", "thuong_hoi_quan", 4, rt);
        for pk in "great_seat city market town village".split(' ') {
            db.places.get_mut(id(1)).unwrap().kind = Some(pk.into());
            let buy = econ::bulk_buy(&mut db, vip, "l1", "pill1", 1, 0.0);
            let sell = econ::market_sell_quote(&db, vip, "l1", "pill1", 1).expect("sell");
            let hag = haggle_prices(buy.total_stones, sell, true, HaggleOptions::default());
            assert!(buy.ok && sell < buy.total_stones && hag.sell < hag.buy);
        }
    }
    db.upsert_item(id(101), fj!({"id": "i101", "kind": "pill", "template_id": "pill1", "owner_id": vip.to_string(), "value": 100.0, "qty": 10.0, "market_class": "pill1"}));
    db.upsert_item(id(102), fj!({"id": "i102", "kind": "pill", "template_id": "pill1", "owner_id": out.to_string(), "value": 100.0, "qty": 10.0, "market_class": "pill1"}));
    put_gp(&mut db, "l1", "v1", "thuong_hoi_quan", 4, 3);
    db.places.get_mut(id(1)).unwrap().kind = Some("market".into());
    per_m(&mut db, vip).thien_phu = Some(fj!({"mi_luc": 50.0}));
    per_m(&mut db, vip).extras.shift_remove("sell_price_pct");
    set_st(&mut db, s1, vip, 0.0, 0.0);
    let mk = db.markets.get_mut("mk:s1").unwrap();
    let pj = json!({"sold_at": {"l1": {"pill1": 500.0}}});
    mk.fields.insert("player".into(), pj);
    let sq = |p, it| econ::market_sell_quote(&db, p, "l1", it, 1);
    assert!(sq(vip, "i101") > sq(out, "i102"));
    let mut rq = refinery::RefineRequest::default();
    (rq.grade, rq.hoa_purity) = (3, 100.0);
    let (nm, tr) = (refinery::OP_NAMED, refinery::OP_TIER_RAISE);
    for rt in [0, 5, 20] {
        let z = 0.5 * (f64::from(rt) + 1.0);
        let fm = 0.70 + 0.30 * gp::h_red(f64::from(rt) + 1.0, 0.25);
        let fc = |b| refinery::fuel_cut_with_bonus(data, 100.0, 10, b);
        assert!(fc(0.12 * (z / (1.0 + z))) < 0.40 && fm > 0.70 && fm * (1.0 - fc(0.0)) > 0.42);
        let rf = |op: &str, t| {
            let mut r = rq.clone();
            (r.op, r.tier, r.from_tier) = (op.into(), t, t);
            refinery::compute_fuel(data, &r, fm)
        };
        assert!(rf(nm, 2) + rf(tr, 2) + rf(tr, 3) == rf(nm, 4));
    }
    let gh0 = refinery::grade_heat(data, 1, 1.0, 2.0, 0.0, 0, 0.0);
    let gh1 = refinery::grade_heat(data, 1, 1.0, 2.0, 0.0, 0, 0.04);
    assert!(gh1 > gh0 && gh1 < gh0 + 0.08 && refinery::grade_cap(data, 1, 99, 5.0, 99.0) <= 3);
    let (recs, is_bt) = (alchemy::all_recipes_from_gd(data), alchemy::is_breakthrough);
    let nr = recs.iter().find(|r| !is_bt(r) && r.price >= 100.0).unwrap();
    let br = recs.iter().find(|r| is_bt(r)).unwrap();
    let af = |id, m| alchemy::recipe_fuel_gd(data, id, m);
    assert!(af(&nr.id, 0.80) < af(&nr.id, 1.0) && af(&br.id, 0.80) == Some(0));
    let ao = alchemy::recipe_odds_gd(data, &nr.id, 5, 100.0, 50.0, 0.0, 12.0).unwrap();
    assert!((5.0..=95.0).contains(&ao.total));
    db.great_projects.clear();
    put_gp(&mut db, "l1", "v1", "dan_lo", 3, 0);
    let _ = econ::s7_economy(&mut db, &ecfg, None);
    let m1 = db.markets.get("mk:s1").unwrap();
    let cr = m1.fields.get("crafted").unwrap();
    let ps = |k: &str| cr[k]["ps_at"].as_f64().unwrap();
    let exp_ps = 1.0 - (1.0 - ecfg.crafted.ps) / (1.0 + 0.1 * 4.5);
    assert!(okf(ps("pill1"), exp_ps) && okf(ps("talisman1"), ecfg.crafted.ps));
    let tkc = mk_gp("l1", "v1", "tang_kinh_cac", 3, 0, gp::STANDING_INTACT);
    let pk = |k| gp::project_perk_value(data, &tkc, k);
    let pb = |k| gp::project_per_stage_bonus(data, &tkc, k);
    assert!(okf(pb("intake_tier_roll"), 0.45) && okf(pb("institutions_equiv"), 3.0));
    assert!(pk("extra_shelf_base") == Some(1.0) && pk("extra_shelf_r4") == Some(2.0));
    let cpc = cong_phap::CongPhapConfig::from_game_data(data);
    let bm = cong_phap_progress::mastery_gain(&cpc, 50.0, true, 1.0);
    let sm = 1.0 + pk("mastery_m").unwrap() * 0.5;
    assert!(pk("extra_shelf_cap") == Some(2.0) && sm > 1.0 && sm < 1.25 && bm * sm > bm);
}
