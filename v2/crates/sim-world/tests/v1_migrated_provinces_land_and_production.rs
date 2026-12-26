//! Wave 15 M10: Provinces (F1-F6), population, shocks/modifiers, access, site growth, seat moves,
//! sect halls, uncapped works, land qi, map production (H/H2/I/A), map works/abodes, map change.

use std::{path::PathBuf, sync::OnceLock};

use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, IdKey, OrdMap, PersonId, PlaceId, SectId, gmath, rng::fnv1a_64_str};
use sim_data::{DataVal, FsAssetSource, GameData, MarketRecord, PlaceRecord, ProvinceRecord};
use sim_rules::character::linh_can::LinhCan;
use sim_rules::character::stat_sheet::{HallStatDef, SheetContext, StatSheet, build_with_context};
use sim_rules::crafting::talismans::success_chance_from_inputs;
use sim_rules::cultivation::{cong_phap::CongPhapConfig, rules::cultivation_rate};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_world::demographics::s2_intake::sect_effective_capacity;
use sim_world::economy as we;
use sim_world::provinces::{
    self as pr, buildings as pb, cave_abode as ca, map_production as mp, provinces_season as ps,
};
use sim_world::sects::{economy as se, works as sw, works_eval as swe};

const NKT: &str = "ngung_khi_thao";
const TT: &str = "tinh_thiet";
static REAL_GD: OnceLock<GameData> = OnceLock::new();

macro_rules! j {
    ($($t:tt)*) => { serde_json::from_value(json!($($t)*)).unwrap() };
}
macro_rules! chk {
    ($($a:expr => $b:expr),+ $(,)?) => {{
        $(let (x, y) = ($a, $b); assert!((x - y).abs() <= 1e-4, "{}: {x} != {y}", stringify!($a));)+
    }};
    (eps $e:expr; $($a:expr => $b:expr),+ $(,)?) => {{
        $(let (x, y) = ($a, $b); assert!((x - y).abs() <= $e, "{}: {x} != {y}", stringify!($a));)+
    }};
}

#[cfg(test)]
mod h {
    use super::*;

    pub fn gd() -> &'static GameData {
        REAL_GD.get_or_init(|| {
            let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
            let g = GameData::load(&FsAssetSource::new(&dir, None)).expect("load assets/data");
            pr::init_province_configs_from_gd(&g);
            we::init_economy_from_gd(&g);
            se::init_sect_economy_from_gd(&g);
            g
        })
    }
    pub fn id<T: IdKey>(n: u32) -> T {
        T::from_raw(n).expect("id")
    }
    pub fn dv<'a>(m: &'a OrdMap<String, DataVal>, p: &[&str]) -> &'a DataVal {
        let v = m.get(p[0]).unwrap();
        p[1..].iter().fold(v, |c, &k| c.get(k).unwrap())
    }
    pub fn dvf(m: &OrdMap<String, DataVal>, p: &[&str]) -> f64 {
        dv(m, p).as_f64().unwrap()
    }
    pub fn pv(db: &WorldDb, n: u32) -> &ProvinceRecord {
        db.provinces.get(id(n)).unwrap()
    }
    pub fn pvm(db: &mut WorldDb, n: u32) -> &mut ProvinceRecord {
        db.provinces.get_mut(id(n)).unwrap()
    }
    pub fn pl(db: &WorldDb, n: u32) -> &PlaceRecord {
        db.places.get(id(n)).unwrap()
    }
    pub fn plm(db: &mut WorldDb, n: u32) -> &mut PlaceRecord {
        db.places.get_mut(id(n)).unwrap()
    }
    pub fn pv_f(db: &WorldDb, n: u32, g: &str) -> f64 {
        pv(db, n).production_value.as_ref().unwrap()[g]
            .as_f64()
            .unwrap()
    }
    pub fn rg_f(db: &WorldDb, n: u32, g: &str) -> f64 {
        let reg = db.regions.get(id(n)).unwrap();
        reg.production_value.as_ref().unwrap()[g].as_f64().unwrap()
    }
    pub fn mk<'a>(db: &'a WorldDb, k: &str) -> &'a Value {
        db.markets.get("mk:s1").unwrap().fields.get(k).unwrap()
    }
    pub fn mk_set(db: &mut WorldDb, m: &str, k: &str, v: Value) {
        db.markets.get_mut(m).unwrap().fields.insert(k.into(), v);
    }
    pub fn set_blds(db: &mut WorldDb, n: u32, spec: &str) {
        let mut m = Map::new();
        for (i, tok) in spec.split(',').filter(|s| !s.is_empty()).enumerate() {
            let (kd, lvs) = tok.split_once(':').unwrap();
            let lv: i64 = lvs.parse().unwrap();
            let mut k = kd.to_owned();
            if m.contains_key(&k) {
                k = format!("{kd}_{i}");
            }
            let st = if lv < 0 { "ruined" } else { "active" };
            let v = json!({"id":k,"kind":kd,"level":lv.abs(),"state":st,"unpaid":0,"ruined":lv<0});
            m.insert(k, v);
        }
        pvm(db, n).buildings = Some(Value::Object(m));
    }
    pub fn set_cover(db: &mut WorldDb, m: &str, c: f64) {
        let r = |k| json!({"kind":k,"cover":c,"p":1.0,"s":100.0,"bs":1.0,"d_scale":1.0});
        let cls = json!({"herb1": r("herb"), "beast1": r("beast")});
        mk_set(db, m, "classes", cls);
    }
    pub fn make_db() -> WorldDb {
        let _ = gd();
        let mut db = WorldDb::new();
        let mkr = |s: &str| MarketRecord {
            id: s.into(),
            fields: OrdMap::new(),
        };
        db.markets
            .insert("mk_calibration".into(), mkr("mk_calibration"));
        for i in 1u32..=2 {
            let (sid, rid, lid) = (format!("s{i}"), format!("r{i}"), format!("l{i}"));
            let s: SectId = id(i);
            let kind = if i == 1 { "city" } else { "town" };
            let lp = if i == 1 { 50.0 } else { 40.0 };
            let sr = j!({"id":sid,"key":format!("sect_{sid}"),"name":format!("S{i}"),"kind":"great","status":"active","hq_place_id":lid,"wars":[],"levels":{"holdings":4,"institutions":4,"military":4,"trade":4},"dials":{"tax":2,"openness":2}});
            db.upsert_sect(s, sr);
            db.ledger.seed_balance(&Holder::Sect(s), 200_000.0);
            let pool = Holder::Pool(MarketKey(sid.clone()));
            db.ledger.seed_balance(&pool, 50_000.0);
            let rr = j!({"id":rid,"name":format!("R{i}"),"holder":sid,"places":[lid]});
            db.regions.insert_with_id(id(i), rr);
            let pl0 = j!({"id":lid,"continent_id":i,"name":format!("P{i}"),"kind":kind,"region_id":rid,"province_id":format!("v{i}"),"holder":sid,"density":1.0,"qi":{"land_density":1.0,"shares":{"kim":40.0,"tho":60.0}},"local":{"pop":lp,"pop0":(i==1).then_some(lp)}});
            db.places.insert_with_id(id(i), pl0);
            let pv0 = j!({"id":format!("v{i}"),"key":format!("p{i}"),"name":format!("V{i}"),"region_id":rid,"kind":"settlement","seat_kind":kind,"seat_place":lid,"places":[lid],"road_tiles":2,"river_tiles":1,"population":100.0,"p0":100.0,"own_value":{},"modifiers":[],"buildings":{}});
            db.provinces.insert_with_id(id(i), pv0);
            let mk_id = format!("mk:{sid}");
            db.markets.insert(mk_id.clone(), mkr(&mk_id));
            mk_set(&mut db, &mk_id, "id", json!(mk_id));
            mk_set(&mut db, &mk_id, "sect_id", json!(sid));
            mk_set(&mut db, &mk_id, "regions", json!({rid: {"acc": 1.0}}));
            set_cover(&mut db, &mk_id, 1.0);
        }
        db
    }
    pub fn find_seed(p: &str, tgt: Option<&str>, t: i64, ruin: bool, wall: f64) -> String {
        let cfg = ps::province_config();
        for i in 0_u64..200_000 {
            let seed = format!("m10_{}_{i}", tgt.unwrap_or("q"));
            let ok = cfg.events.kinds.iter().all(|(ek, ec)| {
                let h = fnv1a_64_str(&format!("prov_ev:{seed}:{p}:{ek}:{t}"));
                let mut rng = GodotPcg32::from_seed(h);
                let (hit, want) = (f64::from(rng.randf()) < ec.chance, tgt == Some(ek.as_str()));
                let lim = ec.ruin_chance / (1.0 + ec.wall_soften * wall);
                hit == want && (!want || !ruin || f64::from(rng.randf()) < lim)
            });
            if ok {
                return seed;
            }
        }
        panic!("no seed for {tgt:?}");
    }
    pub fn tick_p(db: &mut WorldDb, yr: i32, sn: u32) -> pr::ProvinceSeasonReport {
        let s = find_seed("v1", None, i64::from(yr) * 4 + i64::from(sn), false, 0.0);
        pr::s6_provinces(db, sn, yr, &s)
    }
}
use h::*;

#[test] // Suite 1: unit/world/provinces_test.gd
fn s01_provinces_shapes_slots_forwarding_and_rule10() {
    let g = gd();
    let (mut ns, mut nw, mut ngs, mut nm, mut reg_of) = (0, 0, 0, 0, OrdMap::new());
    for (_, _, p) in g.provinces.iter() {
        assert!(p.region_id > 0);
        reg_of.insert(p.key.as_str(), p.region_id);
        ns += usize::from(p.kind == "settlement");
        nw += usize::from(p.kind == "wilderness");
        ngs += usize::from(p.seat_kind_opt.as_deref() == Some("great_seat"));
        let mg = p.stats.main_good_opt.as_deref();
        nm += usize::from(mg.is_some_and(|s| !s.is_empty()));
        if p.kind == "wilderness" && !p.passes_to.is_empty() {
            chk!(eps 0.003; p.passes_to.iter().map(|x| x.share).sum::<f64>() => 1.0);
        }
    }
    let (mut lakes, mut across) = (0usize, 0usize);
    for (_, _, p) in g.places.iter() {
        lakes += usize::from((190..=194).contains(&p.id));
        let k = p.province.as_str();
        across += usize::from(!k.is_empty() && reg_of.get(k) != Some(&p.region_id));
    }
    let cfg = ps::province_config_from_gd(g);
    assert!(g.provinces.len() == 705 && ns == 472 && nw == 233 && ngs == 7 && nm > 400);
    assert!(lakes == 5 && across <= 15 && cfg.provinces_version == 2 && cfg.wild_hops == 6);
    assert!(cfg.economy_reads_provinces);
    chk!(cfg.secondary_share => 0.35);
    let cap = |k, sk, p| pb::building_slots_cap(&j!({"kind":k,"seat_kind":sk,"population":p}));
    let c = |sk| cap("settlement", sk, 25.0);
    assert_eq!(cap("wilderness", "village", 80.0), 1);
    assert!(c("village") == 5 && c("market") == 6 && c("town") == 6 && c("sect_hall") == 6);
    assert_eq!([c("minor_seat"), c("city"), c("great_seat")], [7, 8, 9]);
    let bcfg = &g.province_buildings.config;
    let gs = dv(bcfg, &["start", "great_seat"]).as_list().unwrap();
    let cnt = |k| {
        fn head(r: &DataVal) -> Option<&str> {
            r.as_list()?.first()?.as_str()
        }
        gs.iter().filter(|r| head(r) == Some(k)).count()
    };
    assert!(cnt("gathering_array") == 2 && cnt("road") == 3 && cnt("warding_wall") == 1);
    let z = ["storehouse", "market_hall", "warding_wall"];
    assert!(z.iter().all(|k| pb::building_upkeep(k, 4) == 0.0));
    let tx = dv(bcfg, &["sect_extra", "thien_xu", "held_provinces"]);
    let has_tx = |k| tx.as_list().unwrap().iter().any(|x| x.as_str() == Some(k));
    assert!(has_tx("warding_wall") && has_tx("caravan_post"));
    let ptl = dvf(bcfg, &["start_level", "per_track_level"]);
    assert!(gmath::round(12.0 * ptl) as i64 == 4);
    assert!(dv(bcfg, &["lore_specialty", "tran_su"]).as_str() == Some("formation_hall"));
    let mut db = make_db();
    plm(&mut db, 1).local.as_mut().unwrap().herbs = vec![j!({"herb":NKT,"fit":0.8})];
    let v1 = pvm(&mut db, 1);
    (v1.seat_kind, v1.own_value) = (Some("great_seat".into()), Some(json!({NKT: 100.0})));
    v1.neighbours = j!([{"province":"v4","border":5},{"province":"v6","border":5}]);
    set_blds(&mut db, 1, "gathering_array:4,gathering_array:4");
    let v3 = j!({"id":"v3","key":"p3","name":"V3","region_id":"r1","kind":"settlement","seat_kind":"village","population":20.0,"p0":20.0,"own_value":{NKT:50.0},"neighbours":[{"province":"v4","border":5}],"modifiers":[],"buildings":{}});
    let v4 = j!({"id":"v4","key":"p4","name":"V4","region_id":"r1","kind":"wilderness","seat_kind":"village","population":0.0,"p0":0.0,"own_value":{NKT:200.0,TT:60.0},"neighbours":[{"province":"v1","border":5},{"province":"v3","border":5}],"modifiers":[{"stat":"production","scope":"herb","kind":"inc","value":-0.7,"seasons":-1,"event":"blight"}],"buildings":{}});
    let v5 = j!({"id":"v5","key":"p5","name":"V5","region_id":"r1","kind":"wilderness","seat_kind":"village","population":0.0,"p0":0.0,"own_value":{TT:999.0},"modifiers":[],"buildings":{}});
    let v6 = j!({"id":"v6","key":"p6","name":"V6","region_id":"r2","kind":"wilderness","seat_kind":"village","population":0.0,"p0":0.0,"own_value":{TT:400.0},"neighbours":[{"province":"v1","border":5}],"modifiers":[],"buildings":{}});
    for (n, v) in [(3u32, v3), (4, v4), (5, v5), (6, v6)] {
        db.provinces.insert_with_id(id(n), v);
    }
    let gp = j!({"id":"gp_ld","kind":"linh_dien","place_id":"l1","province_id":"v1","continent_id":1,"stage":5,"standing_state":"intact","work_phase":"completed"});
    db.great_projects.insert("gp_ld".into(), gp);
    let rep = tick_p(&mut db, 1201, 1);
    let arr = &pl(&db, 1).qi.as_ref().unwrap()["layer2"]["sect_array"];
    assert!(arr["level"].as_i64() == Some(8) && arr["by"].as_str() == Some("province"));
    let v1_h = pv_f(&db, 1, NKT);
    let r1c = rep.econ_cache.reg_val_by_class.get("r1").unwrap();
    assert!(v1_h > 130.0);
    chk!(pv_f(&db, 3, NKT) => 80.0, pv_f(&db, 3, TT) => 30.0, rg_f(&db, 1, NKT) => v1_h + 80.0);
    chk!(rg_f(&db, 1, TT) => 60.0, *r1c.get("ore1").unwrap() => 60.0);
}

#[test] // Suite 2: unit/world/population_test.gd
fn s02_population_f3_growth_famine_war_and_workforce() {
    let mut db = make_db();
    let pop = |d: &WorldDb, n| pv(d, n).population.unwrap();
    db.regions.get_mut(id(1)).unwrap().holder = Some(json!(""));
    db.markets.shift_remove("mk:s1");
    (pvm(&mut db, 1).p0, pvm(&mut db, 1).population) = (Some(json!(10.0)), Some(10.0));
    tick_p(&mut db, 1201, 2);
    chk!(pop(&db, 1) => 10.0);
    tick_p(&mut db, 1202, 0);
    chk!(pv(&db, 1).capacity.unwrap() => 12.0, pop(&db, 1) => 10.05, pl(&db, 1).local.as_ref().unwrap().pop.unwrap() => 50.25, db.regions.get(id(1)).unwrap().pop_units.unwrap() => 10.05);
    pvm(&mut db, 1).population = Some(20.0);
    tick_p(&mut db, 1203, 0);
    chk!(pop(&db, 1) => 16.0);
    pvm(&mut db, 1).population = Some(1.0);
    tick_p(&mut db, 1204, 0);
    assert!(pop(&db, 1) >= 3.0 - 1e-9);
    set_blds(&mut db, 1, "granary:2");
    tick_p(&mut db, 1205, 0);
    chk!(pv(&db, 1).capacity.unwrap() => 13.0);
    let mut d2 = make_db();
    set_cover(&mut d2, "mk:s1", 0.3);
    (pvm(&mut d2, 1).p0, pvm(&mut d2, 1).population) = (Some(json!(10.0)), Some(10.0));
    tick_p(&mut d2, 1201, 0);
    chk!(pop(&d2, 1) => 9.0);
    set_cover(&mut d2, "mk:s1", 1.0);
    d2.sects.get_mut(id(1)).unwrap().wars = Some(json!(["s2"]));
    pvm(&mut d2, 1).population = Some(10.0);
    tick_p(&mut d2, 1202, 0);
    chk!(pop(&d2, 1) => 9.5);
    set_cover(&mut d2, "mk:s1", 0.0);
    let tide = json!([{"stat":"capacity","scope":"","kind":"inc","value":0.0,"seasons":4,"event":"beast_tide"}]);
    for (pid, p) in [(1u32, 35.0), (2, 80.0)] {
        let v = pvm(&mut d2, pid);
        (v.p0, v.population, v.modifiers) = (Some(json!(100.0)), Some(p), Some(tide.clone()));
    }
    tick_p(&mut d2, 1203, 0);
    let pl2 = pl(&d2, 2).local.as_ref().unwrap();
    chk!(pop(&d2, 1) => 30.0, pl(&d2, 1).local.as_ref().unwrap().pop.unwrap() => 15.0, d2.regions.get(id(1)).unwrap().pop_units.unwrap() => 30.0);
    chk!(pop(&d2, 2) => 76.0, pl2.pop0.unwrap() => 40.0, pl2.pop.unwrap() => 30.4);
}

#[test] // Suite 3a: unit/world/province_events_test.gd (F4 inc + more)
fn s03_province_events_f4_inc_and_more() {
    let mut db = make_db();
    let bl = json!({"stat":"production","scope":"herb","kind":"inc","value":-0.7,"seasons":4,"event":"blight"});
    pvm(&mut db, 1).own_value = Some(json!({NKT: 670.0, TT: 100.0}));
    pvm(&mut db, 1).modifiers = Some(json!([bl.clone()]));
    tick_p(&mut db, 1201, 1);
    chk!(pv_f(&db, 1, NKT) => 201.0, pv_f(&db, 1, TT) => 100.0);
    pvm(&mut db, 1).modifiers =
        Some(json!([bl, {"stat":"production","scope":"","kind":"more","value":0.5,"seasons":-1}]));
    tick_p(&mut db, 1201, 2);
    chk!(pv_f(&db, 1, NKT) => 301.5, pv_f(&db, 1, TT) => 150.0);
}

#[test] // Suite 3b: unit/world/province_events_test.gd (shocks, walls, ruin, states)
fn s03_province_events_shocks_walls_ruin_and_states() {
    let mut db = make_db();
    pvm(&mut db, 1).own_value = Some(json!({NKT: 100.0, TT: 100.0}));
    let pm = json!([{"stat":"production","scope":"","kind":"more","value":0.0,"seasons":-1,"event":"perm"}]);
    pvm(&mut db, 1).modifiers = Some(pm);
    let bs = find_seed("v1", Some("blight"), 1201 * 4 + 1, false, 0.0);
    pr::s6_provinces(&mut db, 1, 1201, &bs);
    let has_ev = |d: &WorldDb, ev: &str| {
        let ms = pv(d, 1).modifiers.as_ref().unwrap();
        ms.as_array().unwrap().iter().any(|x| x["event"] == ev)
    };
    assert!(has_ev(&db, "blight") && pv(&db, 1).states == Some(json!(["struck"])));
    chk!(pv_f(&db, 1, NKT) => 30.0);
    for s in 2..=5u32 {
        tick_p(&mut db, 1201 + (s / 4) as i32, s % 4);
    }
    assert!(!has_ev(&db, "blight") && has_ev(&db, "perm"));
    let rs = find_seed("v1", Some("raid"), 1205 * 4 + 1, false, 0.0);
    let (mut db_b, mut db_w, mut db_d) = (make_db(), make_db(), make_db());
    pvm(&mut db_b, 1).own_value = Some(json!({TT: 100.0}));
    pvm(&mut db_w, 1).own_value = Some(json!({TT: 100.0}));
    set_blds(&mut db_w, 1, "warding_wall:5");
    for d in [&mut db_b, &mut db_w, &mut db_d] {
        pr::s6_provinces(d, 1, 1205, &rs);
    }
    chk!(pv_f(&db_b, 1, TT) => 70.0, pv_f(&db_w, 1, TT) => 85.0);
    assert_eq!(pv(&db_b, 1).modifiers, pv(&db_d, 1).modifiers);
    let mut dt = make_db();
    plm(&mut dt, 1).kind = Some("spirit_vein".into());
    plm(&mut dt, 1).site = Some(json!({"kind":"ore","resource":TT,"base_output":100.0}));
    set_blds(&mut dt, 1, "warding_wall:3,spirit_fields:2");
    let ts = find_seed("v1", Some("beast_tide"), 1205 * 4 + 1, true, 3.0);
    pr::s6_provinces(&mut dt, 1, 1205, &ts);
    let b = pv(&dt, 1).buildings.as_ref().unwrap();
    assert!(b["spirit_fields"]["state"] == "ruined" && b["warding_wall"]["state"] == "active");
    let is_n = |x: &Value| x["province_id"] == "v1" && x["newsworthy"] == true;
    let bt = Some("province_beast_tide");
    let ns = dt
        .events
        .iter()
        .filter(|(_, e)| e.event_type.as_deref() == bt);
    assert_eq!(
        ns.filter(|(_, e)| e.data.as_ref().is_some_and(is_n))
            .count(),
        1
    );
    tick_p(&mut dt, 1205, 2);
    let l2 = &pl(&dt, 1).qi.as_ref().unwrap()["layer2"];
    assert!(l2.get("worked_mine").is_none());
    let mut ds = make_db();
    tick_p(&mut ds, 1206, 1);
    assert_eq!(pv(&ds, 1).states, Some(json!(["normal"])));
    ds.sects.get_mut(id(1)).unwrap().wars = Some(json!(["s2"]));
    tick_p(&mut ds, 1206, 2);
    assert_eq!(pv(&ds, 1).states, Some(json!(["war_touched"])));
}

#[test] // Suite 4: unit/world/access_test.gd
fn s04_access_f6_usage_road_lift_and_economy() {
    let mut db = make_db();
    assert!(ps::province_config().economy_reads_provinces);
    let v1 = pvm(&mut db, 1);
    (v1.seat_kind, v1.road_tiles, v1.river_tiles) = (Some("village".into()), Some(0), Some(0));
    (v1.infra_old, v1.own_value) = (Some(900.0), Some(json!({})));
    let rg = json!({"r1":{"acc":1.0,"d_r":{"herb1":2000.0}}});
    mk_set(&mut db, "mk:s1", "regions", rg);
    tick_p(&mut db, 1201, 1);
    let v1_u = pv(&db, 1).usage.as_ref().and_then(Value::as_f64);
    chk!(pv(&db, 1).infra.unwrap() => 1000.0, pv(&db, 1).access.unwrap() => 0.5);
    assert_eq!(pv(&db, 1).states, Some(json!(["under_connected"])));
    set_blds(&mut db, 1, "road:3");
    tick_p(&mut db, 1201, 2);
    chk!(pv(&db, 1).access.unwrap() => 0.8);
    let mut d2 = make_db();
    let w1 = pvm(&mut d2, 1);
    (w1.seat_kind, w1.road_tiles, w1.river_tiles) = (Some("village".into()), Some(0), Some(0));
    (w1.infra_old, w1.own_value) = (None, Some(json!({NKT: 1000.0})));
    let v3 = j!({"id":"v3","key":"p3","name":"V3","region_id":"r1","kind":"settlement","seat_kind":"great_seat","population":50.0,"p0":50.0,"infra_old":1000.0,"own_value":{NKT:1000.0},"modifiers":[],"buildings":{}});
    d2.provinces.insert_with_id(id(3), v3);
    let rep = tick_p(&mut d2, 1201, 1);
    let r1c = rep.econ_cache.reg_val_by_class.get("r1").unwrap();
    let acc = mk(&d2, "regions")["r1"]["acc"].as_f64().unwrap();
    chk!(pv(&d2, 1).access.unwrap() => 0.5, *r1c.get("herb1").unwrap() => 2000.0, acc => 0.75);
    let ec = we::economy_config();
    we::s1_begin_season(&mut d2, 1201, 1, 4805);
    we::s7_economy(&mut d2, ec, Some(&rep.econ_cache));
    let sup = mk(&d2, "classes")["herb1"]["supply_last"].as_f64().unwrap();
    let col = ec.supply.s_max * 5.0 / (5.0 + ec.supply.h_half);
    let hf = ec.supply.h0 + ((1.0 - ec.supply.h0) / ec.supply.s_max) * col;
    chk!(sup => hf * 2000.0 * 0.75, v1_u.unwrap_or(f64::NAN) => 2000.0);
}

#[test] // Suite 5: unit/world/site_growth_test.gd
fn s05_site_growth_minor_cap_demotion_old_and_stone() {
    let mut db = make_db();
    let p1 = j!({"id":"l1","kind":"mine","region_id":"r1","province_id":"v1","qi":{"land_density":1.3},"site_grade":"minor","site":{"kind":"ore","resource":TT,"grade":"minor","base_output":6.25,"reserve":225.0,"reserve_max":375.0}});
    let p3 = j!({"id":"l3","kind":"mine","region_id":"r1","province_id":"v1","qi":{"land_density":1.6},"site":{"kind":"ore","resource":TT,"grade":"small","base_output":62.5,"reserve":3000.0,"reserve_max":3750.0}});
    let p4 = j!({"id":"l4","kind":"mine","region_id":"r1","province_id":"v1","qi":{"land_density":1.6},"site_grade":"minor","site":{"kind":"linh_thach","resource":"linh_thach","grade":"minor","base_output":180.0,"reserve":5000.0,"reserve_max":10800.0}});
    db.places.insert_with_id(id(1), p1);
    db.places.insert_with_id(id(3), p3);
    db.places.insert_with_id(id(4), p4);
    pvm(&mut db, 1).places = vec!["l1".into(), "l3".into(), "l4".into()];
    let gr = |d: &WorldDb, n| -> String {
        let s = pl(d, n).site.as_ref().unwrap();
        s["grade"].as_str().unwrap().into()
    };
    let step = |d: &mut WorldDb, spec: &str, sn: u32| {
        set_blds(d, 1, spec);
        tick_p(d, 1201 + (sn / 4) as i32, sn % 4);
    };
    step(&mut db, "mine_works:1", 1);
    assert_eq!(gr(&db, 1), "minor");
    step(&mut db, "mine_works:2", 2);
    let s2 = pl(&db, 1).site.as_ref().unwrap();
    assert_eq!(gr(&db, 1), "small");
    chk!(eps 0.01; s2["reserve"].as_f64().unwrap() / s2["reserve_max"].as_f64().unwrap() => 0.6);
    step(&mut db, "mine_works:9", 3);
    assert!(gr(&db, 1) == "medium" && gr(&db, 3) == "small" && gr(&db, 4) == "minor");
    step(&mut db, "mine_works:-9", 5);
    assert_eq!(gr(&db, 1), "minor");
}

#[test] // Suite 6: unit/world/seat_moves_test.gd
fn s06_seat_moves_arrays_halls_rule2a_and_payers() {
    let g = gd();
    let m = &g.world_map_meta;
    let p_k = |k: &str| g.places.get_by_key(k).unwrap();
    let sm = |k| {
        let mut it = m.great_sects.iter().chain(&m.minor_sects);
        it.find(|x| x.get("key").and_then(DataVal::as_str) == Some(k))
            .unwrap()
    };
    let s_seat = |k| sm(k).get("seat").and_then(DataVal::as_i64);
    let s_arr = |k| {
        let v = sm(k).get("seat_array_density");
        v.and_then(DataVal::as_f64).unwrap_or(0.0)
    };
    assert!(s_seat("phuong_minh") == Some(449) && s_seat("thuy_vi") == Some(1110));
    chk!(s_arr("phuong_minh") => 0.65, s_arr("thuy_vi") => 0.10, s_arr("ngao_tuyet") => 0.0);
    chk!(s_arr("yen_quang") => 0.0, s_arr("tung_dao") => 0.0);
    let ch = |pid, h, nm| {
        let p = p_k(pid);
        p.kind == "sect_hall" && p.name == nm && p.hall_of == h
    };
    assert!(ch("l3", "bang_tam", "Cựu Các") && ch("l7", "thinh_vu", "Vũ Lâu"));
    assert!(ch("l6", "phuong_minh", "Ngô Đồng Đình"));
    chk!(dvf(&g.map_works.config, &["prebuilt_density", "sect_hall"]) => 0.2);
    let bt = p_k("l214");
    assert!(bt.kind == "great_seat" && bt.name == "Băng Tâm Các");
    assert_eq!(bt.former_name, "Hồ Thiên Phái");
    let (mut lanes, mut lb) = (0usize, None);
    for r in &m.routes {
        let g = |k| r.get(k).and_then(DataVal::as_i64);
        let is_ln = r.get("kind").and_then(DataVal::as_str) == Some("lane");
        if is_ln && (g("a") == Some(214) || g("b") == Some(214)) {
            lanes += 1;
            lb = g("b");
        }
    }
    assert!(lanes == 1 && lb == Some(1346));
    assert!(p_k("l302").extra.get("site_kind").and_then(DataVal::as_str) == Some("beast_lair"));
    assert!(p_k("l263").extra.get("no_site").and_then(DataVal::as_bool) == Some(true));
    let pv0 = g.provinces.get_by_key("prov_phan_vu").unwrap();
    let tv = g.provinces.get_by_key("prov_r19_30").unwrap();
    let p80 = g.provinces.get_by_key("prov_p80").unwrap();
    assert!(pv0.seat_kind_opt.as_deref() == Some("great_seat") && pv0.seat_place == Some(449));
    assert!(tv.kind == "settlement" && tv.seat_place == Some(874));
    assert!(p80.seat_kind_opt.as_deref() == Some("city") && p80.seat_place != Some(423));
    for (_, _, pr0) in g.provinces.iter() {
        if pr0.seat_kind_opt.as_deref() == Some("minor_seat") {
            let k = format!("l{}", pr0.seat_place.unwrap());
            assert_eq!(p_k(&k).kind, "minor_seat");
        }
    }
    let mut db = make_db();
    let s3: SectId = id(3);
    let sr = j!({"id":"s3","name":"YQ","kind":"minor","status":"active"});
    db.upsert_sect(s3, sr);
    let l3 = j!({"id":"l3","kind":"minor_seat","sect_id":"s3","province_id":"v1"});
    db.places.insert_with_id(id(3), l3);
    pvm(&mut db, 1).places.push("l3".into());
    let payers = pb::provinces_by_payer(&db);
    assert!(payers.get(&id(1)).unwrap().contains(&id(1)) && payers.get(&s3).is_none());
}

#[test] // Suite 7: unit/world/sect_halls_test.gd
fn s07_sect_halls_tally_sheet_ps_at_and_repair() {
    let g = gd();
    let mut db = make_db();
    let bs = "formation_hall:3,alchemy_hall:5,talisman_hall:4,gathering_array:-4";
    set_blds(&mut db, 1, bs);
    pr::tally_halls(&mut db);
    let sh = |h| pr::sect_hall(&db, "s1", h);
    assert!(sh("formation_hall") == 3 && sh("alchemy_hall") == 5);
    let mut hdefs = OrdMap::new();
    for hk in ["alchemy_hall", "formation_hall", "talisman_hall"] {
        let dv0 = g.province_buildings.kinds.get(hk).unwrap();
        let pick = |f| {
            let mut o = OrdMap::new();
            if let Some(DataVal::Map(m)) = dv0.get(f) {
                for (k, v) in m.iter() {
                    if let Some(n) = v.as_f64() {
                        o.insert(k.clone(), n);
                    }
                }
            }
            o
        };
        let (ms, ss) = (pick("member_stats"), pick("seat_stats"));
        let hd = HallStatDef {
            name: hk.into(),
            member_stats: ms,
            seat_stats: ss,
        };
        hdefs.insert(hk.into(), hd);
    }
    let mut ah = OrdMap::new();
    ah.insert("alchemy_hall".into(), 2.0);
    ah.insert("formation_hall".into(), 2.0);
    ah.insert("talisman_hall".into(), 4.0);
    let mem = j!({"id":"p10","realm_index":2,"sect_id":"s1"});
    let mut ctx = SheetContext::default();
    (ctx.sect_halls, ctx.hall_defs, ctx.at_sect_seat) = (Some(&ah), Some(&hdefs), true);
    let at_s = build_with_context(g, &mem, &ctx, &[]);
    ctx.at_sect_seat = false;
    let aw_s = build_with_context(g, &mem, &ctx, &[]);
    chk!(at_s.total("alchemy_success") => 10.0, aw_s.total("alchemy_success") => 0.0, aw_s.total("formation_power_pct") => 6.0);
    let sc = |b| success_chance_from_inputs(g, 60.0, 2, 50.0, 0.0, 0.0, b).total;
    assert!(sc(at_s.total("talisman_success")) > sc(0.0));
    let eco = se::sect_economy_config_for(g);
    let kn = swe::SectWorksKnobs::resolve(Some(g));
    let cs =
        swe::collect_work_candidates(&eco, &kn, &db, id(1), &[id(1)], Some("gathering_array"), 20);
    assert!(cs.len() == 1 && cs[0].is_repair);
    let free = i64::from(sw::free_level(&eco, &db, id(1), "institutions"));
    chk!(eps 1.0; cs[0].cost => 0.5 * pb::building_cost_with_free("gathering_array", 4, free));
    let cr_in = json!({"pill1":{"kind":"pill","p":1.0,"s":50.0},"artifact2":{"kind":"artifact","p":1.0,"s":50.0}});
    mk_set(&mut db, "mk:s1", "crafted", cr_in);
    we::s1_begin_season(&mut db, 1201, 1, 4805);
    we::s7_economy(&mut db, we::economy_config(), None);
    let (cr, pk) = (mk(&db, "crafted"), &g.province_buildings.kinds);
    chk!(cr["pill1"]["ps_at"].as_f64().unwrap() => 1.0 - 0.2 / 1.5, cr["artifact2"]["ps_at"].as_f64().unwrap() => 0.8);
    chk!(dvf(pk, &["meditation_chamber", "step_per_level"]) => 0.005, dvf(pk, &["recruitment_hall", "intake_per_level"]) => 0.1);
    chk!(sect_effective_capacity(&eco, &db, id(1), db.sects.get(id(1)).unwrap()) => 320.0);
}

#[test] // Suite 8: unit/world/works_uncapped_test.gd
fn s08_works_uncapped_surcharge_prod_and_saving() {
    let g = gd();
    let ga5 = gmath::round(3000.0 * gmath::pow(2.5, 4.0));
    chk!(pb::building_cost_with_free("spirit_grove", 6, 6) => 64_000.0, pb::building_cost_with_free("spirit_grove", 6, 4) => 256_000.0);
    chk!(pb::building_cost_with_free("gathering_array", 5, 5) => ga5);
    let ore = |b, r| json!({"kind":"ore","resource":TT,"base_output":b,"reserve":r,"reserve_max":r,"worked":true});
    let mut db = make_db();
    (plm(&mut db, 1).kind, plm(&mut db, 1).site) = (Some("mine".into()), Some(ore(100.0, 6000.0)));
    set_blds(&mut db, 1, "spirit_grove:7,mine_works:8,vein_dressing:7");
    let eco = se::sect_economy_config_for(g);
    let kn = swe::SectWorksKnobs::resolve(Some(g));
    let cs =
        swe::collect_work_candidates(&eco, &kn, &db, id(1), &[id(1)], Some("spirit_grove"), 20);
    assert!(cs.len() == 1 && cs[0].level == 8);
    let free = i64::from(sw::free_level(&eco, &db, id(1), "institutions"));
    chk!(cs[0].cost => pb::building_cost_with_free("spirit_grove", 8, free));
    tick_p(&mut db, 1201, 1);
    chk!(pl(&db, 1).site.as_ref().unwrap()["works_prod"].as_f64().unwrap() => 1.01);
    let mut up = pl(&db, 1).clone();
    up.site.as_mut().unwrap()["works_prod"] = json!(3.0);
    chk!(mp::site_output(&up, 1.0, 1.0) => 400.0);
    let mut ds = make_db();
    let ds1 = plm(&mut ds, 1);
    (ds1.kind, ds1.site) = (Some("mine".into()), Some(ore(500.0, 30_000.0)));
    let sc = swe::collect_work_candidates(&eco, &kn, &ds, id(1), &[id(1)], None, 20);
    assert!(sc[0].cost / sc[0].value.max(1e-9) <= kn.save_payback_max);
    let bud = sc[0].cost * (1.0 - we::economy_config().demand.goods_frac) / 3.0;
    we::s1_begin_season(&mut ds, 1201, 0, 4804);
    let (mut seas, mut ordered) = (0u32, false);
    while seas < 6 && !ordered {
        let mut ctx = sw::WorkBuildCtx::default();
        (ctx.year, ctx.season, ctx.member_count) = (1201, seas, 20);
        let out = sw::build_best_with_gd(&eco, Some(g), &mut ds, id(1), "auto", bud, ctx).unwrap();
        assert!(out.spent <= bud + 1e-6);
        ordered = out.track != "saving" && out.spent > 0.0;
        seas += 1;
    }
    assert!(ordered && seas >= 3 && ds.ledger_gap().abs() < 1e-5);
}

#[test] // Suite 9: unit/world/land_qi_test.gd
fn s09_land_qi_bounds_mu_formula_a_and_rate() {
    let g = gd();
    assert!(g.places.len() >= 200);
    for (_, _, p) in g.places.iter() {
        assert!(!p.qi.is_empty() && (0.3..=2.4).contains(&f64::from(p.density)) && p.danger >= 1.0);
        let sh = p.qi.get("shares").unwrap().as_map().unwrap();
        chk!(eps 0.5; sh.iter().filter_map(|(_, v)| v.as_f64()).sum::<f64>() => 100.0);
    }
    let mu = &g.world_map_meta.mu;
    let mu_of = |e: &str| *mu.get(e).unwrap();
    chk!(eps 0.01; ["moc", "hoa", "tho", "kim", "thuy"].iter().map(|e| mu_of(e)).sum::<f64>() => 1.0);
    let mr = &g.world_map_config.match_rules;
    let (k, un) = (dvf(mr, &["match_gain"]), dvf(mr, &["match_unowned_rate"]));
    let fl = dvf(mr, &["match_land_min"]);
    let lmatch = |lc: &LinhCan, spec: &str| -> f64 {
        let mut s = 0.0;
        for (e, &m) in mu.iter() {
            let p = lc.purity(e);
            if p > 0.0 {
                let own = lc.elements.contains_key(e) || lc.variants.contains_key(e);
                let mut sv = 0.0;
                for t in spec.split(',') {
                    if let Some(v) = t.strip_prefix(e).and_then(|r| r.strip_prefix(':')) {
                        sv = v.parse().unwrap();
                    }
                }
                s += (if own { 1.0 } else { un }) * (p / 100.0) * (sv / 100.0 - m);
            }
        }
        (1.0_f64 + k * s).max(fl)
    };
    let mut lc = LinhCan::default();
    lc.elements.insert("hoa".into(), 86.0);
    lc.elements.insert("moc".into(), 40.0);
    lc.elements.insert("thuy".into(), 10.0);
    let w = 1.0 + 0.86 * (0.66 - mu_of("hoa")) - 0.40 * mu_of("moc") - 0.10 * mu_of("thuy");
    let mut pure = LinhCan::default();
    pure.elements.insert("moc".into(), 200.0);
    let mut rlc = LinhCan::default();
    rlc.elements.insert("hoa".into(), 60.0);
    rlc.road.insert("kim".into(), 20.0);
    let rw = 1.0 - 0.60 * mu_of("hoa") + un * 0.20 * (1.0 - mu_of("kim"));
    assert!(lmatch(&pure, "moc:90,hoa:2,tho:3,kim:2,thuy:3") > 2.0);
    chk!(lmatch(&lc, "hoa:66,tho:27,kim:7") => w, lmatch(&pure, "hoa:25,tho:25,kim:25,thuy:25") => fl, lmatch(&rlc, "kim:100") => rw);
    let p = j!({"id":"p1","linh_can":{"elements":{"hoa":60.0},"variants":{},"road":{}}});
    let sh = StatSheet::new(g, false, false);
    let cp = CongPhapConfig::from_game_data(g);
    let base = cultivation_rate(&p, g, &sh, 1.0, false, 1.0, &cp).total;
    chk!(cultivation_rate(&p, g, &sh, 1.0, false, w, &cp).total => base * w);
}

#[test] // Suite 10: unit/world/map_production_test.gd
fn s10_map_production_formulas_splits_and_blessed_land() {
    let mut db = make_db();
    chk!(mp::reserve_factor(0.9) => 1.0, mp::reserve_factor(0.55) => 0.85, mp::reserve_factor(0.10) => 0.25);
    let mine = j!({"id":"l1","holder":"s1","site":{"base_output":10000.0,"reserve":330000.0,"reserve_max":600000.0,"worked":true,"works_prod":0.26}});
    let rec_w = 60_000.0 + 6000.0 * (1.0 - 625.0 / 7000.0);
    chk!(eps 0.01; mp::site_output(&mine, 0.85, 1.0) => 9104.0, mp::next_reserve(330_000.0, 10_000.0, 600_000.0, 9104.0, 0.01) => 327_896.0);
    chk!(eps 0.01; mp::next_reserve(60_000.0, 10_000.0, 600_000.0, 625.0, 0.01) => rec_w);
    let p1 = j!({"id":"l1","kind":"town","region_id":"r1","province_id":"v1","holder":"s1","qi":{"land_density":1.1,"shares":{"kim":38.0}},"local":{"pop":4.12,"pop0":4.12,"s_top":38.0,"ore":TT,"herbs":[{"herb":NKT,"fit":0.8},{"herb":"thanh_tam_lien","fit":0.7},{"herb":"hoa_linh_chi","fit":0.65}]}});
    db.places.insert_with_id(id(1), p1);
    mp::s6_map_prod(&mut db, true, false);
    let out = pl(&db, 1).local.as_ref().unwrap();
    assert_eq!(out.last_herbs.iter().map(|(_, &v)| v).sum::<i64>(), 364);
    assert!(out.last_herbs.get(NKT) > out.last_herbs.get("hoa_linh_chi"));
    chk!(out.last_ore.unwrap() => 208.0);
    let mut d2 = make_db();
    let p1b = j!({"id":"l1","kind":"beast_lair","region_id":"r1","province_id":"v1","holder":"s1","site":{"kind":"beast","resource":"yeu_cot","base_output":100.0,"reserve":6000.0,"reserve_max":6000.0,"worked":true}});
    let p2o = j!({"id":"l2","kind":"city","region_id":"r2","province_id":"v2","holder":"s2","site":{"kind":"ore","resource":TT,"base_output":30.0,"reserve":6000.0,"reserve_max":6000.0,"worked":true}});
    d2.places.insert_with_id(id(1), p1b);
    d2.places.insert_with_id(id(2), p2o);
    mp::s6_map_prod(&mut d2, true, false);
    let r1 = |g| rg_f(&d2, 1, g);
    chk!(r1("hoa_hinh_yeu_dan") => 38.0, r1("yeu_cot") => 308.0, r1("yeu_dan") => 154.0);
    chk!(r1("yeu_dan_kim") => 77.0, r1("yeu_hon_tinh") => 38.0, r1("yeu_thu_bi") => 308.0);
    chk!(r1("yeu_vuong_cot") => 77.0, rg_f(&d2, 2, TT) => 450.0);
    let mut dh = make_db();
    let hg = |a: &str| Some(j!([{"herb":a,"fit":1.0},{"herb":"hoa_linh_chi","fit":1.0}]));
    for (n, pk) in [(1u32, "city"), (2, "blessed_land")] {
        let p = j!({"id":format!("l{n}"),"kind":pk,"region_id":format!("r{n}"),"province_id":format!("v{n}"),"holder":format!("s{n}"),"tile":[10,10],"herb_grounds":[{"herb":"hoa_than_qua","fit":1.0},{"herb":"hoa_linh_chi","fit":1.0}],"herb_site":{"resource":"herb","kind":"herb","grade":"large","base_output":3300.0,"reserve_max":100000.0,"reserve":100000.0,"worked":true}});
        dh.places.insert_with_id(id(n), p);
    }
    dh.places
        .insert_with_id(id(3), j!({"id":"l3","kind":"city","tile":[10,10]}));
    mp::s6_map_prod(&mut dh, true, false);
    let wb = &pl(&dh, 1).herb_site.as_ref().unwrap().by_good;
    let bb = &pl(&dh, 2).herb_site.as_ref().unwrap().by_good;
    chk!(*wb.get("hoa_than_qua").unwrap() => 194.0, *wb.get("hoa_linh_chi").unwrap() => 3106.0);
    chk!(*bb.get("hoa_than_qua").unwrap() => 2200.0, *bb.get("hoa_linh_chi").unwrap() => 1100.0);
    plm(&mut dh, 1).herb_grounds = hg("xich_huyet_dang");
    plm(&mut dh, 2).herb_grounds = hg("xich_huyet_dang");
    mp::s6_map_prod(&mut dh, true, false);
    let b1 = &pl(&dh, 1).herb_site.as_ref().unwrap().by_good;
    assert_eq!(b1, &pl(&dh, 2).herb_site.as_ref().unwrap().by_good);
}

#[test] // Suite 11: unit/world/map_works_test.gd
fn s11_map_works_formulas_j_m_and_abode_lifecycle() {
    let g = gd();
    let mw = &g.map_works.config;
    let sa5 = gmath::round(3000.0 * gmath::pow(2.5, 4.0));
    chk!(ca::work_cost_lt(g, "spirit_grove", 1).unwrap() => 2000.0, ca::work_cost_lt(g, "spirit_grove", 3).unwrap() => 8000.0);
    chk!(ca::work_cost_lt(g, "sect_array", 5).unwrap() => sa5, ca::price_mult(1, 5) => 4.0);
    chk!(dvf(mw, &["prebuilt_density", "city"]) => 0.30, dvf(mw, &["settled_density_cap"]) => 1.8);
    chk!(dvf(mw, &["furnish_per_grade"]) * 3.0 => 0.15);
    assert!(dv(mw, &["grade_realm_min", "4"]).as_i64() == Some(2));
    assert!(ca::grade_cost(1, 0) == 0 && ca::claim_fee(0) == 2);
    assert!(ca::grade_after(3, 0) == 2 && ca::free_level(2) == 4);
    assert!((1..=5).all(|x| ca::slots(x) == x + 1));
    let mut db = make_db();
    assert!(pr::effective_max_grade(&db, "l1") == 4 && pr::effective_max_grade(&db, "l2") == 3);
    let (p1, l3): (PersonId, PlaceId) = (id(1), id(3));
    let p_rec =
        j!({"id":"p1","name":"H","alive":true,"is_player":true,"realm_index":2,"location_id":"l3"});
    db.upsert_person(p1, p_rec);
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 50_000.0);
    let ab = j!({"id":"l3","name":"Ab","kind":"abode","qi":{"abode":{"state":"left","grade":2}}});
    db.places.insert_with_id(l3, ab);
    ca::set_home_array_density(plm(&mut db, 3), 0.25);
    we::s1_begin_season(&mut db, 1201, 0, 4804);
    assert!(ca::claim_abode(&mut db, p1, "l3").unwrap() == 1);
    assert!(ca::raise_abode(&mut db, p1, "l3").unwrap() == 2);
    pr::s6_abode(g, &mut db, "m10_ab", 4805);
    assert_eq!(db.people.get(p1).unwrap().abode_grade, Some(2));
    ca::leave_abode(&mut db, p1, "l3");
    chk!(ca::home_array_density(pl(&db, 3)) => 0.25);
    assert!(db.ledger_gap().abs() < 1e-5);
}

#[test] // Suite 12: unit/world/map_change_test.gd
fn s12_map_change_cycles_transfer_and_scars() {
    let mut db = WorldDb::new();
    let op = |p, t, s| pr::realm_state(p, t, s).open;
    let realm: PlaceRecord = j!({"id":"l1","name":"Thử Cảnh","cycle":{"every_seasons":40,"open_seasons":3,"rumour_lead":4}});
    let gate: PlaceRecord =
        j!({"id":"l9","name":"Thiết Mã Cảnh","cycle":{"every_seasons":120,"open_seasons":4}});
    assert_eq!((0..40).filter(|&t| op(&realm, t, "seed")).count(), 3);
    assert!((0..120).any(|t| op(&gate, t, "1") != op(&gate, t, "2")));
    db.places.insert_with_id(id(1), realm);
    let rumoured = (0..80_i32).fold(false, |acc, t| {
        let ns = pr::s6_map_change(&mut db, t / 4, (t % 4) as u32, "seed");
        acc || ns.iter().any(|n| n.category == "realm_rumour")
    });
    let ev = |d: &WorldDb, t: &str| d.events.iter().any(|(_, e)| e.event_type == Some(t.into()));
    assert!(rumoured && ev(&db, "realm_opened") && ev(&db, "realm_closed"));
    db.upsert_sect(id(1), j!({"id":"s1","name":"A","status":"active"}));
    db.upsert_sect(id(2), j!({"id":"s2","name":"B","status":"active"}));
    let l2 = j!({"id":"l2","name":"Thôn","holder":"s1","territory":"s1"});
    let r1 = j!({"id":"r1","name":"Vùng","holder":"s1","places":["l2"]});
    db.places.insert_with_id(id(2), l2);
    db.regions.insert_with_id(id(1), r1);
    assert!(pr::transfer(&mut db, "r1", "s2", 1201, 0, "a war"));
    assert!(pl(&db, 2).holder == Some(json!("s2")) && pl(&db, 2).territory == Some(json!("s2")));
    assert!(ev(&db, "territory_change"));
    let l3 = j!({"id":"l3","name":"Cốc","density":1.2,"qi":{"shares":{"moc":40.0,"hoa":10.0,"tho":20.0,"kim":10.0,"thuy":20.0}}});
    db.places.insert_with_id(id(3), l3);
    let mut push = OrdMap::new();
    push.insert("hoa".into(), 30.0);
    assert!(pr::scar(&mut db, "l3", -0.3, &push, 1201, 0, "battle"));
    let ps = pl(&db, 3);
    let sh = ps.qi.as_ref().unwrap()["shares"].as_object().unwrap();
    chk!(eps 1e-3; ps.density.unwrap() => 0.9, sh.values().filter_map(Value::as_f64).sum::<f64>() => 100.0);
    assert!(sh["hoa"].as_f64().unwrap() > 10.0 && ps.scars.as_ref().map(Vec::len) == Some(1));
}
