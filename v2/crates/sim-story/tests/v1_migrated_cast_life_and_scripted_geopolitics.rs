//! Wave 15 M16 — Migrated v1 GdUnit4 invariants for CastLifeEngine, Scripted Geopolitics & Eras,
//! Di Nguyện `fallback_actor` cascades, Connected Web ripples & `news` propagation, and Evergreen.

use serde_json::{Value, json};
use sim_core::{GodotPcg32 as Rng, *};
use sim_data::*;
use sim_rules::text::{DialogueExtras, ListenerTie};
use sim_state::{Holder, MarketKey, WorldDb as W};
use sim_story::cast_life::arrivals::{CourtshipArcDef, *};
use sim_story::cast_life::marriages::*;
use sim_story::events::{conditions::has_flag_active, resolve_choice, stories::*};
use sim_story::interaction::{dialogue_voice::*, verbs::*};
use sim_story::scripted::{ScriptedEventDef as Swe, *};
use sim_story::{data_cache::*, evergreen::*};
use sim_world::provinces::great_projects::{contribute_project, stage_upgrade_cost};
use sim_world::sects::{politics::*, wars::*};
use sim_world::tick_ctx::{ActorClaims as Cl, TickCtx};
use sim_world::ties::{families::*, run_s8b_ties, ties_ops::*, ties_pin::add_pinned};
use std::{collections::*, num::NonZeroU32, path::PathBuf, sync::OnceLock};

const BASE_W: &str = r#"{"r":[[1,{"id":"r1","name":"Băng Hải","continent_id":1,"holder":"s1"}],[2,{"id":"r2","name":"Thiên Xu Nguyên","continent_id":2,"holder":"s2"}],[3,{"id":"r3","name":"Nam Minh Châu","continent_id":3,"holder":"s3"}]],"l":[[1,{"id":"l1","name":"Băng Tâm Các","continent_id":42,"region_id":"r1","province_id":"v1","kind":"great_seat","density":1.8,"hidden":false,"open":true,"qi":{"shares":{"kim":20,"moc":20,"thuy":20,"hoa":20,"tho":20}}}],[2,{"id":"l2","name":"Thiên Xu Phong","continent_id":101,"region_id":"r2","province_id":"v2","kind":"great_seat","density":1.9,"hidden":false,"open":true,"qi":{"shares":{"kim":20,"moc":20,"thuy":20,"hoa":20,"tho":20}}}],[3,{"id":"l3","name":"Lạc Hà Độ","continent_id":205,"region_id":"r3","province_id":"v3","kind":"great_seat","density":1.6,"hidden":false,"open":true,"qi":{"shares":{"kim":20,"moc":20,"thuy":20,"hoa":20,"tho":20}}}],[4,{"id":"l4","name":"Hàn Sương Thành","continent_id":43,"region_id":"r1","province_id":"v1","kind":"city","density":1.5,"hidden":false,"open":true,"qi":{"shares":{"kim":20,"moc":20,"thuy":20,"hoa":20,"tho":20}}}],[5,{"id":"l5","name":"Băng Kính Cốc","continent_id":44,"region_id":"r1","province_id":"v2","kind":"minor_seat","density":1.5,"hidden":false,"open":true,"qi":{"shares":{"kim":20,"moc":20,"thuy":20,"hoa":20,"tho":20}}}],[6,{"id":"l6","name":"Tuyết Khê Thôn","continent_id":45,"region_id":"r1","province_id":"v2","kind":"village","density":0.9,"hidden":false,"open":true,"qi":{"shares":{"kim":20,"moc":20,"thuy":20,"hoa":20,"tho":20}}}]],"s":[[1,{"id":"s1","key":"bang_tam","name":"Băng Tâm Các","kind":"great","status":"active","alignment":"chinh","region_id":"r1","hq_place_id":"l1"},10000],[2,{"id":"s2","key":"thien_xu","name":"Thiên Xu Tông","kind":"great","status":"active","alignment":"chinh","region_id":"r2","hq_place_id":"l2"},12000],[3,{"id":"s3","key":"lac_ha","name":"Lạc Hà Tông","kind":"great","status":"active","alignment":"chinh","region_id":"r3","hq_place_id":"l3"},8000],[4,{"id":"s4","key":"han_suong","name":"Hàn Sương Môn","kind":"minor","status":"active","alignment":"chinh","region_id":"r1","hq_place_id":"l1","lord_id":"s1","loyalty":70,"loyalty_state":"loyal"},2000],[5,{"id":"s5","key":"huyet_ma","name":"Huyết Ma Cốc","kind":"great","status":"fallen","alignment":"chinh","region_id":"r3","hq_place_id":"l3"},0]],"m":[[1,{"id":"mk:s1","fields":{"sect_id":"s1","regions":{"r1":true},"classes":{"herb_1":{"kind":"herb","p":1.0},"ore_1":{"kind":"ore","p":1.0}},"crafted":{},"event_shocks":[]}}],[2,{"id":"mk:s2","fields":{"sect_id":"s2","regions":{"r2":true},"classes":{"herb_1":{"kind":"herb","p":1.0},"ore_1":{"kind":"ore","p":1.0}},"crafted":{},"event_shocks":[]}}],[3,{"id":"mk:s3","fields":{"sect_id":"s3","regions":{"r3":true},"classes":{"herb_1":{"kind":"herb","p":1.0},"ore_1":{"kind":"ore","p":1.0}},"crafted":{},"event_shocks":[]}}]],"p":[[1,{"id":"p1","name":"Lâm Uyên","gender":"male","alive":true,"age":26,"realm_index":1,"stage":1,"location_id":"l1","home_id":"l1","vitality":1,"is_player":true},5000],[2,{"id":"p2","name":"Bạch Ngưng Lộ","cast_key":"bach_ngung_lo","gender":"female","alive":true,"age":26,"realm_index":1,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},250],[3,{"id":"p3","name":"Tô Vân Thanh","cast_key":"to_van_thanh","gender":"male","alive":true,"age":26,"realm_index":1,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},250],[4,{"id":"p4","name":"Thẩm Chiêu Ảnh","cast_key":"tham_chieu_anh","gender":"female","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s2","sect_rank":"noi_mon","location_id":"l2","home_id":"l2","vitality":1},250],[5,{"id":"p5","name":"Lục Thương Hải","cast_key":"luc_thuong_hai","gender":"male","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s2","sect_rank":"noi_mon","location_id":"l2","home_id":"l2","vitality":1},250]],"bs":true}"#;
const C03_W: &str = r#"{"r":[[1,{"id":"r1","name":"Bắc Băng Nguyên","continent_id":1}]],"l":[[1,{"id":"l1","name":"Lê Hoa Am","continent_id":184,"region_id":"r1","kind":"sect_hq","density":1.6,"hidden":false,"open":true}],[2,{"id":"l2","name":"Tầm Kiếm Đường","continent_id":185,"region_id":"r1","kind":"sect_hq","density":1.6,"hidden":false,"open":true}]],"s":[[1,{"id":"s1","key":"le_hoa","name":"Lê Hoa Am","status":"active","hq_place_id":"l1","leader_id":"p2","members":["p2","p3"]},0],[2,{"id":"s2","key":"tam_kiem","name":"Tầm Kiếm Đường","status":"active","hq_place_id":"l2","members":["p4"]},0]],"p":[[1,{"id":"p1","name":"Lâm Uyên","gender":"male","alive":true,"age":26,"realm_index":1,"stage":1,"location_id":"l1","home_id":"l1","vitality":1,"is_player":true},0],[2,{"id":"p2","name":"Thái Lê Tuyết","cast_key":"thai_le_tuyet","gender":"female","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s1","sect_rank":"tong_chu","location_id":"l1","home_id":"l1","marital_status":"vowed","vitality":1},0],[3,{"id":"p3","name":"Văn Thanh Lê","cast_key":"van_thanh_le","gender":"female","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s1","sect_rank":"chan_truyen","location_id":"l1","home_id":"l1","marital_status":"vowed","vitality":1},0],[4,{"id":"p4","name":"Mạc Tam Phong","cast_key":"mac_tam_phong","gender":"male","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s2","sect_rank":"chan_truyen","location_id":"l2","home_id":"l2","marital_status":"single","vitality":1},0]]}"#;
const C03_EX: &str = r#"{"s":[[5,{"id":"s5","key":"muc_van","name":"muc_van","status":"active"},0],[6,{"id":"s6","key":"cuu_cao","name":"cuu_cao","status":"active"},0],[7,{"id":"s7","key":"suong_tung","name":"suong_tung","status":"active"},0]],"p":[[5,{"id":"p5","name":"Lục Truy Vân","cast_key":"luc_truy_van","gender":"male","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s5","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0],[6,{"id":"p6","name":"Sở Cửu Tiêu","cast_key":"so_cuu_tieu","gender":"male","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s6","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0],[7,{"id":"p7","name":"Lương Sương Tùng","cast_key":"luong_suong_tung","gender":"male","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s7","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0]]}"#;
const FB_W: &str = r#"{"l":[[1,{"id":"l1","name":"Hồng Đậu Trang","continent_id":263,"density":1.4,"hidden":false,"open":true}],[2,{"id":"l2","name":"Thính Vũ Lâu","continent_id":874,"density":1.6,"hidden":false,"open":true}]],"s":[[1,{"id":"s1","key":"hong_dau","name":"Hồng Đậu Trang","status":"active","loyalty":60},0],[2,{"id":"s2","key":"thinh_vu","name":"Thính Vũ Lâu","status":"active"},0]],"p":[[1,{"id":"p1","name":"Nghê Hồng Đậu","cast_key":"nghe_hong_dau","gender":"female","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s1","sect_rank":"tong_chu","location_id":"l1","home_id":"l1","vitality":1},0],[2,{"id":"p2","name":"Liễu Đa Thải","cast_key":"lieu_da_thai","gender":"female","alive":true,"age":26,"realm_index":1,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","master_id":"p1","vitality":1},0],[3,{"id":"p3","name":"Tô Bôi Ngâm","cast_key":"to_boi_ngam","gender":"female","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","master_id":"p1","vitality":1},0],[4,{"id":"p4","name":"Ô Thiềm Tử","cast_key":"o_thiem_tu","gender":"male","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s1","sect_rank":"truong_lao","location_id":"l1","home_id":"l1","vitality":1},0],[5,{"id":"p5","name":"Nghê Xuân Chi","cast_key":"nghe_xuan_chi","gender":"female","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s1","sect_rank":"tong_chu","location_id":"l1","home_id":"l1","vitality":1},0],[6,{"id":"p6","name":"Thẩm Sương","gender":"female","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s1","sect_rank":"truong_lao","location_id":"l1","home_id":"l1","vitality":1},0],[7,{"id":"p7","name":"Mạnh Dạ Vũ","cast_key":"manh_da_vu","gender":"female","alive":true,"age":26,"realm_index":3,"stage":1,"sect_id":"s2","sect_rank":"noi_mon","location_id":"l2","home_id":"l2","vitality":1},0],[8,{"id":"p8","name":"Lâm Uyên","gender":"male","alive":true,"age":26,"realm_index":4,"stage":1,"sect_id":"s1","sect_rank":"truong_lao","location_id":"l1","home_id":"l1","is_player":true,"vitality":1},0],[9,{"id":"p9","name":"Xích Linh Hạc","gender":"female","alive":true,"age":26,"realm_index":4,"stage":1,"sect_id":"s1","sect_rank":"truong_lao","location_id":"l1","home_id":"l1","is_beast":true,"vitality":1},0]]}"#;
const FL_T: &str = r#"{"id":"flag:__S__|__N__","kind":"flag","scope_id":"__S__","name":"__N__","value":true,"expires_season":-1}"#;
macro_rules! u {
    (j $s:expr) => {
        serde_json::from_str($s).unwrap()
    };
    (p $d:expr, $n:expr) => {
        $d.people.get(pid($n)).unwrap()
    };
    (pm $d:expr, $n:expr) => {
        $d.people.get_mut(pid($n)).unwrap()
    };
    (r $d:expr) => {
        serde_json::from_str::<W>(&serde_json::to_string($d).unwrap()).unwrap()
    };
}
#[derive(Default, serde::Deserialize)]
#[serde(default)]
struct Spec {
    r: Vec<(u32, RegionRecord)>,
    l: Vec<(u32, PlaceRecord)>,
    s: Vec<(u32, SectRecord, f64)>,
    m: Vec<(u32, MarketRecord)>,
    p: Vec<(u32, PersonRecord, f64)>,
    bs: bool,
}
fn nz(n: u32) -> NonZeroU32 {
    NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN)
}
fn pid(n: u32) -> PersonId {
    PersonId::new(nz(n))
}
fn sid(n: u32) -> SectId {
    SectId::new(nz(n))
}
fn near(a: f64, b: f64) -> bool {
    (a - b).abs() < 1e-5
}
fn wf(d: &W, nm: &str, abs: i64) -> bool {
    has_flag_active(d, "world", nm, abs)
}
fn flush(d: &mut W, abs: i64) {
    let _ = run_s8b_ties(d, &TiesConfig::default(), abs);
}
fn s_rel<'a>(d: &'a W, a: u32, b: &str) -> Option<&'a str> {
    d.sects.get(sid(a))?.relation.as_ref()?.get(b)?.as_str()
}
fn s_att(d: &W, a: u32, b: &str) -> f64 {
    let f = |s: &SectRecord| s.attitude.as_ref()?.get(b)?.as_f64();
    d.sects.get(sid(a)).and_then(f).unwrap_or(0.0)
}
fn flag(d: &mut W, sc: &str, nm: &str) {
    let raw = FL_T.replace("__S__", sc).replace("__N__", nm);
    if let Ok(f) = serde_json::from_str(&raw) {
        d.event_store.set_flag(f);
    }
}
fn gd() -> &'static GameData {
    static GD: OnceLock<GameData> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let src = FsAssetSource::new(dir, None);
        let g = GameData::load(&src).unwrap_or_default();
        install_from_game_data(&g);
        let _ = load_and_install_dialogue_overlays(&src);
        g
    })
}
fn ctx(y: i32, s: u32, sd: u64, pl: u32) -> TickCtx {
    TickCtx {
        year: y,
        season: s,
        abs_season: i64::from(y) * 4 + i64::from(s),
        seed: sd,
        player_id: (pl > 0).then(|| pid(pl)),
        observer_only: false,
        news: Vec::new(),
    }
}
fn war(d: &mut W, a: u32, b: u32, y: i32, s: u32) {
    let w = WarRecord {
        attacker: sid(a),
        defender: sid(b),
        goal: "border_clash".into(),
        target_region: None,
        warscore: 0,
        goal_threshold: 30,
        started_year: y,
        started_season: s,
    };
    open_war(d, &w);
}
fn fr(d: &mut W, a: u32, b: u32, pts: i64, abs: i64) {
    let w = SoftWrite {
        holder: pid(a),
        other: pid(b),
        kind: "friend".into(),
        delta_units: pts,
        season: abs,
        outside_cap: false,
        deed: false,
        floor: false,
        cause: Value::Null,
    };
    write_soft(&TiesConfig::default(), d, &w);
}
fn rswe(d: &mut W, e: &[Swe], r: &mut Rng, ys: (i32, u32), pl: u32) -> S8ScriptedResult {
    tick_s8_scripted(d, e, r, &mut Cl::new(), &mut ctx(ys.0, ys.1, 11, pl))
}
fn s1(d: &mut W, id: &str, ys: (i32, u32), m: &str, r: &mut Rng) -> S8ScriptedResult {
    let (y, s) = ys;
    let raw = format!(
        r#"{{"id":"{id}","year":{y},"season":{s},"required_cast":[],"branches":[{{"branch_id":"default","required_world_flag":null,"forbidden_world_flag":null,"text":"","text_en":"M.","text_vi":"S.","sect_id":null,"sect_treasury_delta":0.0,"sect_loyalty_delta":0.0,"set_world_flags":[],"mutations":{m}}}]}}"#
    );
    serde_json::from_str::<Swe>(&raw)
        .map_or_else(|_| S8ScriptedResult::default(), |e| rswe(d, &[e], r, ys, 1))
}
fn world(specs: &[&str]) -> W {
    let (mut d, mut ps, mut ss, mut bs) = (W::new(), Vec::new(), Vec::new(), false);
    d.world.w_meta = serde_json::from_str(r#"{"seed":108}"#).ok();
    for spec in specs {
        let sp: Spec = serde_json::from_str(spec).unwrap_or_default();
        for (i, x) in sp.r {
            d.regions.insert_with_id(RegionId::new(nz(i)), x);
        }
        for (i, x) in sp.l {
            d.upsert_place(PlaceId::new(nz(i)), x);
        }
        for (i, x, lt) in sp.s {
            let s = sid(i);
            d.sects.insert_with_id(s, x);
            d.ledger.seed_balance(&Holder::Sect(s), lt);
            ss.push(s);
        }
        for (i, m) in sp.m {
            let mk = MarketKey(sid(i).to_string());
            d.markets.insert(m.id.clone(), m);
            d.ledger.seed_balance(&Holder::Pool(mk.clone()), 20_000.0);
            d.ledger.seed_balance(&Holder::Stash(mk), 1_000.0);
        }
        for (i, rec, lt) in sp.p {
            let (id, pl) = (pid(i), rec.is_player);
            d.upsert_person(id, rec);
            let _ = pl.then(|| d.ledger.set_player_id_raw(Some(id)));
            let h = if pl { Holder::Player } else { Holder::Npc(id) };
            d.ledger.seed_balance(&h, lt);
            ps.push(id);
        }
        bs |= sp.bs;
    }
    let _ = bs.then(|| d.ledger.begin_season(&ps, &ss));
    d
}

#[test]
fn m16_cast_life_expedition_war_deploy_and_milestone() {
    const EXP: &str = r#"[["cl_exp","expedition",4,2,2,[{"realm_min":1,"realm_max":4},{"realm_min":1,"realm_max":4}],{"ties_add":[{"a_idx":0,"b_idx":1,"kind":"friend","delta":22}],"set_world_flags":["cl_exp"]}]]"#;
    const WAR: &str = r#"[["w_same","sect_war",8,1,1,[{"sects":["bang_tam"]},{"war_side":"same"}],{"set_world_flags":["cl_war_same"],"market_shock":[{"sect":"bang_tam","good_kind":"herb","delta":0.25,"duration_seasons":4}]}],["w_enemy","sect_war",8,1,1,[{"sects":["bang_tam"]},{"war_side":"enemy"}],{"set_world_flags":["cl_war_enemy"]}]]"#;
    const MS: &str = r#"[["cl_sworn","milestone",0,5,0,[{},{"tie_to_first":"min_friend:60,not_pinned:ket_nghia"}],{"ties_add":[{"a_idx":0,"b_idx":1,"kind":"ket_nghia"}]}]]"#;
    let set = |g: &mut GameData, raw: &str| {
        let mut cl = CastLifeEventsDef::default();
        let fc = ["bach_ngung_lo", "to_van_thanh", "tham_chieu_anh"];
        (cl.max_scenarios_per_season, cl.max_courtships_per_season) = (2, 0);
        cl.featured_cast = fc.map(String::from).into();
        let vs = |v: &Value| v.as_str().unwrap().to_owned();
        for r in serde_json::from_str::<Vec<Value>>(raw).unwrap() {
            let (al, fx) = (DataVal::from_json(&r[5]), DataVal::from_json(&r[6]));
            if let (DataVal::List(al), DataVal::Map(fx)) = (al, fx) {
                let (id, b, h) = (vs(&r[0]), r[4].as_u64().unwrap(), "{a} {b} ({sect_a}).");
                let mut o = ScenarioOutcomeDef::default();
                let mut sc = CastLifeScenarioDef::default();
                (o.id, o.weight, o.effects) = ("ok".into(), 100.0, *fx);
                (o.headline_vi, o.headline_en) = (h.into(), h.into());
                (sc.id, sc.category, sc.year_min, sc.year_max) =
                    (id.clone(), vs(&r[1]), 1205, 1350);
                (sc.actors, sc.outcomes) = (al, vec![o]);
                sc.cooldown_seasons = r[2].as_i64().unwrap() as i32;
                sc.max_fires = r[3].as_u64().unwrap() as u32;
                (sc.requires_sect_war, sc.same_region) = (b & 1 != 0, b & 2 != 0);
                cl.scenarios.intern(id, sc);
            }
        }
        g.cast_life_events = cl;
    };
    let run = |d: &mut W, g: &GameData, y, s| {
        tick_s8_cast_life_from_gd(d, g, &mut Cl::new(), &mut ctx(y, s, 101, 1)).event_ids
    };
    let (mut g, mut d) = (gd().clone(), world(&[BASE_W]));
    set(&mut g, EXP);
    assert!(run(&mut d, &g, 1204, 3).is_empty());
    let e1 = run(&mut d, &g, 1205, 0);
    let t1 = &d.events.get(e1[0]).unwrap().text;
    assert!(e1.len() == 1 && !t1.contains('{') && t1.contains("Băng Tâm Các"));
    flush(&mut d, 4820);
    assert!(d.tie_by_pair(pid(2), pid(3)).is_some() && run(&mut d, &g, 1205, 2).is_empty());
    assert!(run(&mut d, &g, 1206, 0).len() == 1 && run(&mut d, &g, 1216, 0).is_empty());
    set(&mut g, WAR);
    assert!(run(&mut d, &g, 1210, 0).is_empty());
    war(&mut d, 1, 2, 1210, 0);
    assert!(run(&mut d, &g, 1210, 1).len() == 1 && run(&mut d, &g, 1210, 2).len() == 1);
    let mf = &d.markets.get("mk:s1").unwrap().fields;
    let sh = mf.get("event_shocks").unwrap().as_array().unwrap().len();
    assert!(wf(&d, "cl_war_same", 4842) && wf(&d, "cl_war_enemy", 4842));
    assert!(sh == 1 && near(d.ledger_gap(), 0.0));
    let mut dm = world(&[BASE_W]);
    set(&mut g, MS);
    fr(&mut dm, 2, 3, 40, 4848);
    assert!(run(&mut dm, &g, 1212, 0).is_empty());
    fr(&mut dm, 2, 3, 25, 4849);
    assert_eq!(run(&mut dm, &g, 1212, 1).len(), 1);
    flush(&mut dm, 4849);
    assert!(has_pin(&dm, pid(2), pid(3), "ket_nghia") && run(&mut dm, &g, 1212, 2).is_empty());
}

#[test]
fn m16_courtship_three_stage_agency_guardrail_and_war_branch() {
    const ARCS: &str = r#"[{"id":"court_01","actor_a":"bach_ngung_lo","actor_b":"to_van_thanh","start_year":1214,"total_stages":3,"protected_romance_flags":["custom_promise_bnl"],"stages":[{"min_year":1214,"min_friend":35,"branches":[{"branch_id":"spark","requires_sect_war":false,"tie_delta":{"kind":"friend","delta":20},"set_world_flags":["cl_c01_spark"],"headline_en":"Spark {a} {b}"}]},{"min_year":1215,"min_seasons_since_prev":4,"min_friend":50,"branches":[{"branch_id":"trial","requires_sect_war":"peace","tie_delta":{"kind":"friend","delta":20},"set_world_flags":["cl_c01_trial"],"headline_en":"Trial {a} {b}"}]},{"min_year":1216,"min_seasons_since_prev":4,"min_friend":65,"branches":[{"branch_id":"vow","requires_sect_war":"peace","grant_dao_lu":true,"outcome":"dao_lu","set_world_flags":["cl_c01_vow"],"headline_en":"Vow {a} {b}"}]}]},{"id":"c2","actor_a":"tham_chieu_anh","actor_b":"luc_thuong_hai","start_year":1214,"total_stages":1,"stages":[{"min_year":1214,"branches":[{"branch_id":"s1","set_world_flags":["cl_c2"],"headline_en":"{a} {b}"}]}]},{"id":"c3","actor_a":"han_truy_phong","actor_b":"chuong_vu_cam","start_year":1214,"total_stages":1,"stages":[{"min_year":1214,"branches":[{"branch_id":"s1","set_world_flags":["cl_c3"],"headline_en":"{a} {b}"}]}]}]"#;
    const AW: &str = r#"[{"id":"court_cross","actor_a":"bach_ngung_lo","actor_b":"tham_chieu_anh","start_year":1214,"total_stages":2,"stages":[{"min_year":1214,"min_friend":30,"branches":[{"branch_id":"peace_s1","requires_sect_war":"peace","set_world_flags":["cl_x_s1"]}]},{"min_year":1215,"min_seasons_since_prev":4,"branches":[{"branch_id":"war_part","requires_sect_war":true,"outcome":"parted","set_world_flags":["cl_x_parted"]},{"branch_id":"peace_s2","requires_sect_war":"peace","set_world_flags":["cl_x_s2"]}]}]}]"#;
    const P67: &str = r#"{"p":[[6,{"id":"p6","name":"Hàn Truy Phong","cast_key":"han_truy_phong","gender":"male","alive":true,"age":26,"realm_index":1,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0],[7,{"id":"p7","name":"Chương Vũ Cầm","cast_key":"chuong_vu_cam","gender":"female","alive":true,"age":26,"realm_index":1,"stage":1,"sect_id":"s2","sect_rank":"noi_mon","location_id":"l2","home_id":"l2","vitality":1},0]]}"#;
    let _ = gd();
    let adv = |d: &mut W, a: &[CourtshipArcDef], y, s| {
        tick_s8_cast_life(d, &[], a, &mut Cl::new(), &mut ctx(y, s, 401, 1)).advanced_courtships
    };
    let (arcs, mut d): (Vec<CourtshipArcDef>, _) = (u!(j ARCS), world(&[BASE_W, P67]));
    fr(&mut d, 2, 3, 40, 4856);
    assert!(adv(&mut d, &arcs, 1214, 0).len() == 2 && !wf(&d, "cl_c3", 4856));
    flush(&mut d, 4856);
    assert!(adv(&mut d, &arcs, 1214, 2) == ["c3"] && adv(&mut d, &arcs, 1215, 0) == ["court_01"]);
    flush(&mut d, 4860);
    assert_eq!(adv(&mut d, &arcs, 1216, 0), vec!["court_01"]);
    flush(&mut d, 4864);
    assert!(has_pin(&d, pid(2), pid(3), "dao_lu") && adv(&mut d, &arcs, 1217, 0).is_empty());
    let (mut dg, a1) = (world(&[BASE_W]), &arcs[..1]);
    let pf = &a1[0].protected_romance_flags;
    fr(&mut dg, 2, 3, 50, 4856);
    u!(pm &mut dg, 2).attitude = Some(json!(35));
    assert!(is_player_courting_ex(&dg, pid(2), Some(pid(1)), pf, 4856));
    assert!(adv(&mut dg, a1, 1214, 0).is_empty());
    (u!(pm &mut dg, 2).attitude, dg.world.w_npc_arcs) = (Some(json!(20)), None);
    assert_eq!(adv(&mut dg, a1, 1214, 0).len(), 1);
    flush(&mut dg, 4856);
    let fls = [
        ("p1", "custom_promise_bnl"),
        ("world", "ov_her_bach_ngung_lo_bonded"),
    ];
    for (sc, fl) in fls {
        flag(&mut dg, sc, fl);
        assert!(adv(&mut dg, a1, 1215, 0).is_empty());
        dg.event_store.remove_flag(&format!("flag:{sc}|{fl}"));
    }
    dg.world.w_npc_arcs = None;
    assert_eq!(adv(&mut dg, a1, 1215, 0).len(), 1);
    flush(&mut dg, 4860);
    assert!(add_pinned(&mut dg, pid(1), pid(2), "dao_lu", 4864));
    assert!(adv(&mut dg, a1, 1216, 0).is_empty() && !has_pin(&dg, pid(2), pid(3), "dao_lu"));
    let (mut dw, wa): (_, Vec<CourtshipArcDef>) = (world(&[BASE_W]), u!(j AW));
    fr(&mut dw, 2, 4, 35, 4856);
    assert_eq!(adv(&mut dw, &wa, 1214, 0).len(), 1);
    war(&mut dw, 1, 2, 1214, 2);
    assert!(adv(&mut dw, &wa, 1215, 0).len() == 1 && wf(&dw, "cl_x_parted", 4860));
    assert!(!wf(&dw, "cl_x_s2", 4860));
}

#[test]
fn m16_court_03_leave_sect_reload_war_parting_and_1345_guard() {
    fn br(d: &W, id: EventId) -> Option<&str> {
        d.events.get(id)?.data.as_ref()?.get("branch_id")?.as_str()
    }
    let (g, mut gc, cid) = (gd(), gd().clone(), "court_03_glacier_cairn");
    let cl = &mut gc.cast_life_events;
    (cl.scenarios, cl.timed_arrivals) = (CastLifeEventsDef::default().scenarios, Vec::new());
    cl.courtship_arcs.retain(|a| a.id == cid);
    let c03 = |sp: &[&str]| {
        let mut d = world(sp);
        flag(&mut d, "world", "ov_cr_1214_pass_pact_signed");
        fr(&mut d, 3, 4, 70, 4872);
        d
    };
    let s =
        |d: &mut W, y| tick_s8_cast_life_from_gd(d, &gc, &mut Cl::new(), &mut ctx(y, 0, 1001, 1));
    for mode in ["war_crossed", "peaceful_trial"] {
        let mut d = c03(&[C03_W]);
        let _ = (mode == "peaceful_trial")
            .then(|| d.sects.get_mut(sid(1)).unwrap().leader_id = Some("p3".into()));
        assert_eq!(s(&mut d, 1218).advanced_courtships.len(), 1);
        let wl = d.world.w_cast_life.as_ref().unwrap();
        let st = &wl.get("courtships").unwrap()[cid];
        assert!(st["origin_sect_a"] == "s1" && st["origin_sect_b"] == "s2");
        let _ = (mode == "war_crossed").then(|| war(&mut d, 1, 2, 1219, 0));
        let r2 = s(&mut d, 1221);
        let (v, s1) = (u!(p & d, 3), d.sects.get(sid(1)).unwrap());
        assert!(r2.event_ids.len() == 1 && br(&d, r2.event_ids[0]) == Some(mode));
        assert!(v.sect_id.is_none() && v.sect_rank.is_none() && !s1.members.contains(&"p3".into()));
        assert_eq!(v.former_sect_id.as_deref(), Some("s1"));
        assert_eq!(v.marital_status.as_deref(), Some("single"));
        assert!(mode != "peaceful_trial" || s1.leader_id.as_deref() != Some("p3"));
    }
    let mut d = c03(&[C03_W]);
    s(&mut d, 1218);
    s(&mut d, 1221);
    fr(&mut d, 3, 4, 95, 4884);
    let (mut di, mut dw, mut db, mut df) = (u!(r & d), u!(r & d), u!(r & d), u!(r & d));
    flag(&mut di, "world", "cl_player_claimed_van_thanh_le");
    assert!(s(&mut di, 1224).advanced_courtships.is_empty());
    assert_eq!(u!(p & di, 3).marital_status.as_deref(), Some("single"));
    war(&mut dw, 1, 2, 1222, 0);
    let rw = s(&mut dw, 1224);
    assert!(br(&dw, rw.event_ids[0]) == Some("war_parting") && wf(&dw, "cl_court_03_parted", 4896));
    assert!(!has_pin(&dw, pid(3), pid(4), "dao_lu"));
    flag(&mut db, "world", "cl_player_blessed_court_03");
    let rb = s(&mut db, 1224);
    flush(&mut db, 4896);
    assert_eq!(br(&db, rb.event_ids[0]), Some("blessed_vow"));
    assert!(has_pin(&db, pid(3), pid(4), "dao_lu") && near(s_att(&db, 1, "s2"), 10.0));
    u!(pm &mut df, 3).master_id = Some("p4".into());
    assert!(s(&mut df, 1224).event_ids.is_empty());
    let mut ev = convert_scripted_events(g);
    ev.retain(|e| e.id == "swe_cr_1345_continental_golden_tide");
    let mut rng = Rng::from_seed(1);
    for df in ["cl_court_03_trial", "cl_court_03_vow", ""] {
        let (mut x, dep) = (c03(&[C03_W, C03_EX]), !df.is_empty());
        flag(&mut x, "world", "ov_cr_1345_golden_tide_harmony");
        if dep {
            let _ = x.set_person_sect(pid(3), None);
            let v = u!(pm &mut x, 3);
            (v.former_sect_id, v.sect_rank) = (Some("s1".into()), None);
            v.marital_status = Some("single".into());
            flag(&mut x, "world", df);
        }
        assert_eq!(rswe(&mut x, &ev, &mut rng, (1345, 1), 1).fired.len(), 1);
        assert!(wf(&x, "ov_cr_1345_nascent_awakening", 5381) == !dep);
        assert!(wf(&x, "ov_cr_1345_tide_endured", 5381) == dep);
        assert!(u!(p & x, 3).sect_rank.as_deref() == (!dep).then_some("truong_lao"));
    }
}

#[test]
fn m16_can_pair_marry_vetoes_and_timed_pool_arrivals_formula_h() {
    const ARR: &str = r#"[{"cast_key":"han_tuyet_nghi","name":"Hàn Tuyết Nghi","year":1216,"year_max":1350,"season":null,"realm_index":1,"stage":1,"sect_id":"bang_tam","home_continent_id":42,"requires_flags":["arc_glacier_1213"],"gender":"female","romanceable":true,"rank":"noi_mon","born_offset_years":-18,"canonical_dao":"bang","ties_add":[{"other":"bach_ngung_lo","kind":"friend","delta":35}],"set_world_flags":["cl_arr_han"]},{"cast_key":"diep_thanh_lan","name":"Diệp Thanh Lan","year":1220,"year_max":1350,"season":null,"realm_index":0,"stage":2,"sect_id":"thien_xu","home_continent_id":101,"requires_flags":["never_set"],"gender":"female","romanceable":true,"rank":"ngoai_mon","born_offset_years":-19,"or_pool_refill_below":4,"set_world_flags":["cl_arr_diep"]}]"#;
    let _ = gd();
    let mut d = world(&[BASE_W]);
    let cm = |x: &W, a, b, v| can_pair_marry_ex(x, pid(a), pid(b), Some(pid(1)), v);
    d.sects.get_mut(sid(1)).unwrap().marriage_policy = Some(json!("open"));
    assert!(can_pair_marry(&d, pid(2), pid(3), Some(pid(1))));
    assert!(!cm(&d, 2, 2, false) && !cm(&d, 2, 99, false));
    let bad3 = |f: fn(&mut PersonRecord)| {
        let mut x = d.clone();
        f(u!(pm &mut x, 3));
        assert!(!cm(&x, 2, 3, false));
    };
    bad3(|p| p.alive = false);
    bad3(|p| p.age = 17.0);
    bad3(|p| p.parent_id = Some("p2".into()));
    bad3(|p| p.master_id = Some("p2".into()));
    assert!(add_pinned(&mut d, pid(2), pid(5), "dao_lu", 4800) && !cm(&d, 2, 3, false));
    u!(pm &mut d, 5).alive = false;
    let _ = apply_widow_transition(&mut d, pid(5), 1200);
    d.world.w_clock = Some(u!(j r#"{"year":1205,"season_i":0}"#));
    assert!(cm(&d, 2, 3, false));
    d.sects.get_mut(sid(2)).unwrap().marriage_policy = Some(json!("celibate_strict"));
    for vs in ["married", "vowed", "vowed_widow", "solitary"] {
        u!(pm &mut d, 3).marital_status = Some(vs.into());
        assert!(!cm(&d, 2, 3, false) && cm(&d, 2, 3, true) == (vs != "married"));
    }
    u!(pm &mut d, 3).marital_status = Some("single".into());
    assert!(!cm(&d, 2, 4, false) && cm(&d, 2, 4, true));
    d.sects.get_mut(sid(2)).unwrap().marriage_policy = Some(json!("celibate_elders"));
    assert!(cm(&d, 2, 4, false));
    u!(pm &mut d, 4).sect_rank = Some("truong_lao".into());
    assert!(!cm(&d, 2, 4, false) && cm(&d, 2, 4, true));
    let p4 = u!(pm &mut d, 4);
    (p4.sect_rank, p4.authored_rank) = (Some("noi_mon".into()), Some("khach_khanh".into()));
    assert!(!cm(&d, 2, 4, false) && cm(&d, 2, 4, true));
    let (mut da, arr): (_, Vec<CastArrivalDef>) = (world(&[BASE_W]), u!(j ARR));
    let ar = |x: &mut W, y, s| {
        tick_s8_cast_life(x, &arr, &[], &mut Cl::new(), &mut ctx(y, s, 701, 1)).arrivals
    };
    assert!(ar(&mut da, 1214, 0).len() == 1 && wf(&da, "cl_arr_diep", 4856));
    assert!(!wf(&da, "cl_arr_han", 4856));
    flag(&mut da, "world", "arc_glacier_1213");
    let a2 = ar(&mut da, 1216, 1);
    let np = da.people.get(a2[0]).unwrap();
    assert!(a2.len() == 1 && np.realm_index == 1 && near(np.age, 18.0));
    assert!(np.sect_id.as_deref() == Some("s1") && np.location_id.as_deref() == Some("l1"));
    assert!(!np.techniques.is_empty() && near(da.ledger.balance(&Holder::Npc(a2[0])), 0.0));
    flush(&mut da, 4865);
    assert!(da.tie_by_pair(a2[0], pid(2)).is_some() && near(da.ledger_gap(), 0.0));
    assert!(ar(&mut da, 1216, 2).is_empty());
}

#[test]
fn m16_scripted_geopolitics_diplomacy_wars_border_clash_and_trade() {
    const DIP: &str = r#"{"sect_diplomacy":[{"a":"bang_tam","b":"thien_xu","relation":"pact","attitude_delta":10.0},{"a":"bang_tam","b":"lac_ha","relation":"feud","attitude_delta":-10.0,"grudge_delta":20.0},{"a":"thien_xu","b":"lac_ha","relation":"truce","truce_seasons":12},{"a":"bang_tam","b":"huyet_ma","relation":"pact","attitude_delta":50.0}]}"#;
    const WS: &str = r#"{"sect_war_start":[{"attacker":"bang_tam","defender":"thien_xu","goal_kind":"border_clash"},{"attacker":"bang_tam","defender":"lac_ha","goal_kind":"border_clash"}]}"#;
    const OV: &str = r#"{"sect_diplomacy":[{"a":"bang_tam","b":"thien_xu","relation":"pact","attitude_delta":30.0}]}"#;
    const WE: &str = r#"{"sect_war_end":[{"a":"bang_tam","b":"thien_xu","relation":"truce","truce_seasons":16},{"a":"bang_tam","b":"lac_ha","relation":"pact","truce_seasons":0}]}"#;
    const TP: &str = r#"{"trade_partnership":[{"a":"bang_tam","b":"thien_xu","good_kind":"herb","delta":-0.15,"duration_seasons":6,"attitude_delta":20.0,"set_pact":true}]}"#;
    let _ = gd();
    let (mut d, mut rng) = (world(&[BASE_W]), Rng::from_seed(11));
    let rng0 = rng;
    let tr = |x: &W, a, b| x.sects.get(sid(a))?.truce.as_ref()?.get(b)?.as_i64();
    assert!(s1(&mut d, "geo_dip", (1205, 0), DIP, &mut rng).fired == ["geo_dip"]);
    assert!(rng == rng0 && s_rel(&d, 1, "s2") == Some("pact") && s_att(&d, 1, "s2") >= 45.0);
    assert!(s_rel(&d, 1, "s3") == Some("feud") && s_att(&d, 1, "s3") <= -45.0);
    let gr = d.sects.get(sid(1)).unwrap().grudge.as_ref().unwrap()["s3"].as_f64();
    assert!(tr(&d, 2, "s3") == Some(12) && near(gr.unwrap(), -20.0));
    let _ = s1(&mut d, "geo_ws", (1206, 0), WS, &mut rng);
    let _ = s1(&mut d, "geo_over", (1206, 1), OV, &mut rng);
    assert_eq!(s_rel(&d, 1, "s2"), Some("war"));
    let _ = s1(&mut d, "geo_we", (1206, 2), WE, &mut rng);
    assert!(tr(&d, 1, "s2") == Some(16) && s_rel(&d, 1, "s3") == Some("pact"));
    assert!(tr(&d, 1, "s3").is_none());
    let mut dbc = world(&[BASE_W]);
    let bal = |x: &W, n| x.ledger.balance(&Holder::Sect(sid(n)));
    let (t1, t2) = (bal(&dbc, 1), bal(&dbc, 2));
    war(&mut dbc, 1, 2, 1207, 0);
    let mut sm = OrdMap::new();
    sm.insert(sid(1), 5000.0);
    sm.insert(sid(2), 50.0);
    let ok = (0..10u32).any(|st| {
        let (y, s) = (1207 + (st / 4) as i32, st % 4);
        let (done, _) = resolve_wars_with_stats(&mut dbc, &sm, y, s, &mut rng).unwrap();
        assert!(near(dbc.ledger_gap(), 0.0));
        done > 0
    });
    assert!(ok && s_rel(&dbc, 1, "s2") == Some("truce") && bal(&dbc, 1) > t1 && bal(&dbc, 2) < t2);
    assert!(dbc.sects.get(sid(2)).unwrap().status.as_deref() == Some("active"));
    let mut dtp = world(&[BASE_W]);
    let _ = s1(&mut dtp, "geo_tp", (1209, 1), TP, &mut rng);
    assert!(near(dtp.ledger_gap(), 0.0) && rng == rng0);
    for k in ["mk:s1", "mk:s2"] {
        let f = &dtp.markets.get(k).unwrap().fields;
        let cls = f.get("classes").unwrap();
        let sh = f.get("event_shocks").unwrap().as_array().unwrap();
        assert!(near(cls["herb_1"]["p"].as_f64().unwrap(), 0.85));
        assert!(near(cls["ore_1"]["p"].as_f64().unwrap(), 1.0) && sh.len() == 1);
        assert_eq!(sh[0]["expires_season"].as_i64(), Some(4843));
    }
}

#[test]
fn m16_scripted_royal_marriage_guardrail_vassal_loyalty_and_eras() {
    const RM: &str = r#"{"royal_marriage":{"spouse_a":"bach_ngung_lo","spouse_b":"luc_thuong_hai","sect_a":"bang_tam","sect_b":"thien_xu","set_pact":true,"end_war":true,"attitude_delta":25.0,"respect_player_guardrail":true}}"#;
    const EX: &str = r#"{"p":[[6,{"id":"p6","name":"D6","gender":"male","alive":true,"age":26,"realm_index":3,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0],[7,{"id":"p7","name":"D7","gender":"male","alive":true,"age":26,"realm_index":2,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0],[8,{"id":"p8","name":"D8","gender":"male","alive":true,"age":26,"realm_index":1,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0],[9,{"id":"p9","name":"D9","gender":"male","alive":true,"age":26,"realm_index":0,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0],[10,{"id":"p10","name":"D10","gender":"male","alive":false,"age":26,"realm_index":4,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0],[11,{"id":"p11","name":"D11","gender":"male","alive":true,"age":26,"realm_index":4,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","is_beast":true,"vitality":1},0]]}"#;
    const ERA_T: &str = r#"{"region_qi_shift":[{"region_id":1,"d_density":0.45,"push":{"thuy":12.0},"max_places":3,"cause":"golden_age"},{"region_id":2,"d_density":-0.40,"push":{"hoa":15.0},"max_places":3,"cause":"great_drought"}],"great_project_start":[{"sect":"bang_tam","place":42,"kind":"tu_linh_dai_tran"},{"sect":"bang_tam","place":43,"kind":"linh_dien"},{"sect":"bang_tam","place":44,"kind":"nonexistent_kind"},{"sect":"huyet_ma","place":205,"kind":"linh_dien"}],"technique_dissemination":[{"inventor":"bach_ngung_lo","sect":"bang_tam","tech_id":"__T__","layer":3,"recipients":3},{"inventor":"bach_ngung_lo","sect":"bang_tam","tech_id":"fake_tech_xyz","layer":2,"recipients":4}]}"#;
    let (g, mut rng) = (gd(), Rng::from_seed(51));
    let (rng0, mut d, mut dg) = (rng, world(&[BASE_W]), world(&[BASE_W]));
    war(&mut d, 1, 2, 1210, 0);
    let _ = s1(&mut d, "rm_ok", (1210, 2), RM, &mut rng);
    flush(&mut d, 4842);
    assert!(has_pin(&d, pid(2), pid(5), "dao_lu") && s_rel(&d, 1, "s2") == Some("pact"));
    u!(pm &mut dg, 2).attitude = Some(json!(45));
    war(&mut dg, 1, 2, 1211, 0);
    let rg = s1(&mut dg, "rm_guard", (1211, 1), RM, &mut rng);
    flush(&mut dg, 4845);
    assert!(rg.fired == ["rm_guard"] && !has_pin(&dg, pid(2), pid(5), "dao_lu"));
    assert_eq!(s_rel(&dg, 1, "s2"), Some("pact"));
    let lc = [(-25.0, 45.0), (-30.0, 15.0), (200.0, 100.0), (-200.0, 0.0)];
    for (s, (dl, exp)) in lc.into_iter().enumerate() {
        let m = format!(r#"{{"vassal_loyalty":[{{"vassal":"han_suong","delta":{dl}}}]}}"#);
        let _ = s1(&mut d, &format!("v{s}"), (1212, s as u32), &m, &mut rng);
        assert!(near(d.sects.get(sid(4)).unwrap().loyalty.unwrap(), exp));
    }
    let cp = &g.items_cong_phap.templates;
    let (_, tid, _) = cp.iter().find(|x| x.2.layers.as_i64() >= Some(4)).unwrap();
    let mut de = world(&[BASE_W, EX]);
    let t1 = format!(r#"{{"id":"{tid}","layer":1,"level":1}}"#);
    u!(pm &mut de, 7).techniques.insert(tid.into(), u!(j & t1));
    let em = ERA_T.replace("__T__", tid);
    let _ = s1(&mut de, "era_all", (1215, 0), &em, &mut rng);
    let dn = |n| de.places.get(PlaceId::new(nz(n))).unwrap().density.unwrap();
    assert!(rng == rng0 && near(de.ledger_gap(), 0.0));
    assert!(near(dn(1), 2.0) && near(dn(6), 0.9) && near(dn(2), 1.75));
    let gp = de.great_projects.get("l1").unwrap();
    let cost = stage_upgrade_cost(g, "tu_linh_dai_tran", 1);
    assert!(de.great_projects.len() == 1 && gp.stage == 0 && near(gp.pool_lt, 0.0));
    assert!(near(gp.target_cost, cost));
    assert!(contribute_project(&mut de, "l1", pid(1), 500.0).unwrap() > 0.0);
    assert!(near(de.ledger_gap(), 0.0));
    let ly = |n| u!(p & de, n).techniques.get(tid).and_then(|t| t.layer);
    assert!(ly(2) == Some(3) && ly(6) == Some(2) && ly(3) == Some(2) && ly(8) == Some(2));
    assert!(ly(7) == Some(1) && [9, 10, 11, 1, 4].into_iter().all(|n| ly(n).is_none()));
    let dup = s1(&mut u!(r & de), "era_all", (1215, 0), &em, &mut rng);
    assert!(dup.fired.is_empty() && rng == rng0);
}

#[test]
fn m16_scripted_fallback_actor_di_nguyen_cascade_and_ten_events() {
    const DN: &str = r#"{"id":"swe_dn","year":1333,"season":2,"cast_key":"nghe_hong_dau","sect":"hong_dau","required_cast":["nghe_hong_dau"],"fallback_actors":["disciple","widow","sect_successor","elder"],"legacy_title_vi":"Di Nguyện: {fallback_actor}","legacy_title_en":"Legacy: {fallback_actor}","legacy_summary_vi":"{fallback_actor} thắp đèn.","legacy_summary_en":"{fallback_actor} lit lanterns.","branches":[{"branch_id":"default","required_world_flag":null,"forbidden_world_flag":null,"text":"","text_en":"Normal Ghost Market","sect_id":null,"sect_treasury_delta":0.0,"sect_loyalty_delta":0.0,"set_world_flags":["wf_dn"],"mutations":{"vassal_loyalty":[{"vassal":"hong_dau","delta":6.0}],"ties_add":[{"a":"nghe_hong_dau","b":"manh_da_vu","kind":"friend","delta":20}]}}]}"#;
    const TEN: &str = "swe_a7_06,swe_a7_07,swe_a7_16,swe_a7_18,swe_a7_19,swe_a7_37,swe_a7_38,swe_a7_40,swe_a7_41,swe_a7_42,swe_a7_45";
    let (g, ev, mut rng): (_, Swe, _) = (gd(), u!(j DN), Rng::from_seed(2));
    let (rng0, evs) = (rng, std::slice::from_ref(&ev));
    let cases: &[(&[u32], bool, &str, &str)] = &[
        (&[], false, "default", ""),
        (&[1], false, "default:legacy", "Tô Bôi Ngâm"),
        (&[1, 2, 3], true, "default:legacy", "Ô Thiềm Tử"),
        (&[1, 2, 3], false, "default:legacy", "Nghê Xuân Chi"),
        (&[1, 2, 3, 4, 5], false, "default:legacy", "Thẩm Sương"),
        (&[1, 2, 3, 4, 5, 6], false, OUTCOME_SKIPPED_DEAD, ""),
    ];
    for &(dead, pw, tag, want) in cases {
        let mut d = world(&[FB_W]);
        let _ = pw.then(|| assert!(add_pinned(&mut d, pid(1), pid(4), "dao_lu", 4800)));
        dead.iter().for_each(|&id| u!(pm &mut d, id).alive = false);
        let r = rswe(&mut d, evs, &mut rng, (1333, 2), 8);
        let m = d.world.w_scripted_events.as_ref();
        let fired = m.and_then(|x| x.get("fired")?.get("swe_dn")?.as_str());
        assert!(rng == rng0 && fired == Some(tag));
        if tag == OUTCOME_SKIPPED_DEAD {
            assert_eq!(r.skipped, vec!["swe_dn"]);
            continue;
        }
        let txt = &d.events.get(r.event_ids[0]).unwrap().text;
        assert!(r.fired == ["swe_dn"] && !txt.contains("{fallback_actor}"));
        assert!(want.is_empty() || txt.contains(want));
        if dead == [1] {
            flush(&mut d, 5334);
            let r2 = rswe(&mut u!(r & d), evs, &mut rng, (1334, 0), 8);
            assert!(d.tie_by_pair(pid(3), pid(7)).is_some() && r2.fired.is_empty());
        }
    }
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let src = FsAssetSource::new(dir, None);
    let ov = |l| -> Value {
        let p = format!("l10n/{l}/world_scripted_events.json");
        serde_json::from_slice(&src.read_bytes(&p).unwrap()).unwrap()
    };
    let (vi_ov, en_ov, has) = (ov("vi"), ov("en"), |s: &str| s.contains("{fallback_actor}"));
    for eid in TEN.split(',') {
        let e = g.scripted_events.get_by_key(eid).unwrap();
        let slug = eid.trim_start_matches("swe_").replace('_', "-");
        let oid = format!("SWE-{slug}-legacy");
        assert!(!e.requires_alive.is_empty() && !e.fallback_actors.is_empty());
        assert!(has(&e.legacy_title_vi) && has(&e.legacy_title_en));
        assert!(has(&e.legacy_summary_vi) && has(&e.legacy_summary_en));
        assert!(vi_ov["records"].get(&oid).is_none() && en_ov["records"].get(&oid).is_none());
    }
    let mut l06 = convert_scripted_events(g);
    l06.retain(|e| e.id == "swe_a7_06");
    let mut d06 = world(&[FB_W]);
    u!(pm &mut d06, 1).alive = false;
    let r06 = rswe(&mut d06, &l06, &mut rng, (1333, 2), 8);
    let e06 = &d06.events.get(r06.event_ids[0]).unwrap().text;
    assert!(r06.fired == ["swe_a7_06"] && wf(&d06, "ov_act7_era_1333_ghost_market_bloom", 5334));
    assert!(e06.contains("Tô Bôi Ngâm") && !has(e06));
}

#[test]
fn m16_connected_web_ripples_dialogue_reactions_and_news_propagation() {
    const RIP: &str = r#"{"sect_relations":[{"a":"bang_tam","b":"thien_xu","delta":-25.0},{"a":"bang_tam","b":"lac_ha","delta":40.0}],"market_shock":[{"sect":"bang_tam","good_kind":"herb","delta":0.30,"duration_seasons":6}],"place_scar":{"place":42,"d_density":-0.25,"push":{"hoa":35.0},"cause":"Eclipse"}}"#;
    const E1: &str = r#"{"id":"e1","year":1217,"season":2,"event_type":"scripted","text":"Stale 10s","news":true,"places":["l3"],"data":{"scripted":true}}"#;
    const E2: &str = r#"{"id":"e2","year":1218,"season":2,"event_type":"scripted","text":"Solar Eclipse","news":true,"places":["l3"],"data":{"scripted":true,"headline_en":"Solar Eclipse at Lạc Hà"}}"#;
    let (g, mut d, mut rng) = (gd(), world(&[BASE_W]), Rng::from_seed(91));
    d.sects.get_mut(sid(1)).unwrap().attitude = Some(json!({"s2":-90.0,"s3":85.0}));
    d.sects.get_mut(sid(2)).unwrap().attitude = Some(json!({"s1":-90.0}));
    d.sects.get_mut(sid(3)).unwrap().attitude = Some(json!({"s1":85.0}));
    let (l1, l6) = (PlaceId::new(nz(1)), PlaceId::new(nz(6)));
    d.places.get_mut(l6).unwrap().hidden = Some(true);
    let _ = s1(&mut d, "swe_rip", (1212, 1), RIP, &mut rng);
    assert!(near(s_att(&d, 1, "s2"), -100.0) && near(s_att(&d, 1, "s3"), 100.0));
    let d1 = d.places.get(l1).unwrap().density.unwrap();
    assert!(near(d1, 1.55) && near(d.ledger_gap(), 0.0));
    let eff = EventEffect::Custom {
        effect_type: "reveal_place".into(),
        payload: json!({"place_id":"l6"}),
    };
    let (mut ch, mut ev_r) = (EventChoice::default(), LiveEvent::default());
    ch.on_success.effects.push(eff);
    (ev_r.root_id, ev_r.choices) = ("p1".into(), vec![ch]);
    assert!(resolve_choice(&mut d, &mut rng, &ev_r, 0, 1212, 1, 4849).ok);
    assert_eq!(d.places.get(l6).unwrap().hidden, Some(false));
    let mut dl = g.npc_dialogue_lines.clone();
    dl.person_lines.clear();
    dl.world_flag_lines
        .retain(|w| w.id == "wfl_01_eclipse_array_global");
    dl.world_flag_lines[0]
        .forbidden_flags
        .push("ov_tca_done".into());
    let mut ov = (*get_dialogue_overlays()).clone();
    let _ = ov.en.as_mut().map(|e| e.person_lines.clear());
    let say = |db: &W, sp: u32, loc: &str, ex: &DialogueExtras<'_>| {
        let inp = BilingualLineInput {
            db,
            dl: &dl,
            speaker: u!(p db, sp),
            listener_id: Some(pid(1)),
            listener_name: "Lâm Uyên",
            listener_realm: 1,
            verb: "greet",
            result: "accept",
            attitude: 20,
            bond_ties: &[],
            target_cast_key: "",
            param_text: "",
            seed_key: "55:10",
            locale: loc,
        };
        select_dialogue_line_localized(&inp, &ov, ex)
    };
    let dx = DialogueExtras::default();
    assert_ne!(say(&d, 2, "vi", &dx).line_key, "world_flag_lines");
    flag(&mut d, "world", "ov_tca_early_resolved");
    let (wv, we) = (say(&d, 2, "vi", &dx), say(&d, 2, "en", &dx));
    assert!(wv.line_key == "world_flag_lines" && !wv.text.contains('{') && !we.text.contains('{'));
    flag(&mut d, "world", "ov_tca_done");
    assert_ne!(say(&d, 2, "vi", &dx).line_key, "world_flag_lines");
    assert!(add_pinned(&mut d, pid(1), pid(4), "dao_lu", 4848));
    let k = ["dao_lu".into()];
    let ties = [ListenerTie {
        cast_key: "tham_chieu_anh",
        kinds: &k,
        name: "Thẩm Chiêu Ảnh",
    }];
    let ex = DialogueExtras {
        listener_ties: &ties,
        ..Default::default()
    };
    let bp = say(&d, 5, "en", &ex);
    assert!(bp.line_key == "bond_lines" && bp.text.contains("Thẩm Chiêu Ảnh"));
    assert!(!bp.text.contains('{') && say(&d, 4, "en", &ex).line_key != "bond_lines");
    let mut dn = world(&[BASE_W]);
    (u!(pm &mut dn, 2).attitude, u!(pm &mut dn, 2).met_player) = (Some(json!(40)), Some(true));
    dn.upsert_event(EventId::new(nz(1)), u!(j E1));
    dn.upsert_event(EventId::new(nz(2)), u!(j E2));
    let st = u!(j r#"{"id":"st_done","story_id":"st_done","status":"done"}"#);
    dn.event_store.stories.insert("st_done".into(), st);
    dl.regional_rumours.clear();
    let rs = [("rr_c", "st_done", "Closed"), ("rr_o", "st_open", "Open")];
    for (i, s, t) in rs {
        let mut r = RegionalRumourDef::default();
        (r.id, r.region_id, r.story_id, r.text) = (i.into(), 1, s.into(), t.into());
        dl.regional_rumours.push(r);
    }
    let ask = |x: &mut W| -> String {
        x.event_store.remove_flag("flag:p1|talk_cnt_p2_4880");
        x.event_store.remove_flag("flag:p1|verb_cd_p2_news");
        u!(pm x, 1).season_time_used = Some(0.0);
        let mut req = VerbExecReq {
            db: x,
            interactions: &g.npc_interactions,
            dialogue: &dl,
            actor_id: pid(1),
            npc_id: pid(2),
            verb_id: "news",
            param: None,
            year: 1220,
            season: 0,
            abs_season: 4880,
            locale: "en",
        };
        let out = exec_verb_from_data(&mut req);
        assert!(out.ok);
        out.line.unwrap().text_en
    };
    assert!(ask(&mut dn).contains("Solar Eclipse") && ask(&mut dn).contains("Open"));
    let (prev, _) = (u!(p & dn, 1).extras.clone(), ask(&mut dn));
    let x1 = &u!(p & dn, 1).extras;
    let (evs, pe) = (x1.get("seen_news_events"), prev.get("seen_news_events"));
    let pr = prev.get("seen_regional_rumours");
    assert!(evs == pe && x1.get("seen_regional_rumours") == pr);
    assert!(!evs.unwrap().as_array().unwrap().contains(&json!("e1")));
}

#[test]
fn m16_evergreen_cycles_past_1350_vassal_splinter_and_24_courtship_protection() {
    const EV_EX: &str = r#"{"l":[[7,{"id":"l7","name":"Thiết Mã Cảnh","region_id":"r1","kind":"secret_realm","density":2.0,"hidden":false,"open":true}]],"p":[[6,{"id":"p6","name":"P6","gender":"male","alive":true,"age":26,"realm_index":0,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","power":2400,"vitality":1},0],[7,{"id":"p7","name":"P7","gender":"female","alive":true,"age":27,"realm_index":1,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","power":2600,"vitality":1},0],[8,{"id":"p8","name":"P8","gender":"male","alive":true,"age":28,"realm_index":0,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","power":2800,"vitality":1},0],[9,{"id":"p9","name":"P9","gender":"female","alive":true,"age":29,"realm_index":1,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","power":3000,"vitality":1},0],[10,{"id":"p10","name":"P10","gender":"male","alive":true,"age":30,"realm_index":0,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","power":3200,"vitality":1},0],[11,{"id":"p11","name":"P11","gender":"female","alive":true,"age":31,"realm_index":1,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","power":3400,"vitality":1},0]]}"#;
    const PM_EX: &str = r#"{"p":[[6,{"id":"p6","name":"Đinh Phá Sơn","cast_key":"dinh_pha_son","gender":"male","alive":true,"age":26,"realm_index":1,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0],[7,{"id":"p7","name":"Đỗ Tiểu Liên","cast_key":"do_tieu_lien","gender":"female","alive":true,"age":26,"realm_index":1,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0],[8,{"id":"p8","name":"Tư Không Minh","gender":"male","alive":true,"age":26,"realm_index":1,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0],[9,{"id":"p9","name":"Tư Mã Nguyệt","gender":"female","alive":true,"age":26,"realm_index":1,"stage":1,"sect_id":"s1","sect_rank":"noi_mon","location_id":"l1","home_id":"l1","vitality":1},0]]}"#;
    let (g, mut d) = (gd(), world(&[BASE_W, EV_EX]));
    let v1 = u!(j r#"{"id":"v1","region_id":"r1"}"#);
    d.provinces.insert_with_id(ProvinceId::new(nz(1)), v1);
    d.sects.get_mut(sid(2)).unwrap().alignment = Some("ma".into());
    let s4 = d.sects.get_mut(sid(4)).unwrap();
    (s4.loyalty, s4.loyalty_state) = (Some(20.0), Some(json!("defiant")));
    let evg = |x: &mut W, y, s| {
        tick_s8_evergreen(x, &mut Cl::new(), &mut ctx(y, s, 77, 1)).cycles_triggered
    };
    let mut seen: BTreeMap<String, usize> = BTreeMap::new();
    for k in (1350..=1530).flat_map(|y| evg(&mut d, y, 0)) {
        *seen.entry(k).or_insert(0) += 1;
    }
    for k in "secret_realm,beast_tide,grand_gathering,prodigy_wave".split(',') {
        assert!(seen.get(k).copied().unwrap_or(0) >= 2);
    }
    assert!(u!(p & d, 1).extras.get("evergreen_prodigy").is_none() && !d.auctions.is_empty());
    assert!(near(d.ledger_gap(), 0.0));
    let (st0, mut dr) = (load_state(&d), u!(r & d));
    assert!(load_state(&dr) == st0 && (1350..=1530).all(|y| evg(&mut dr, y, 0).is_empty()));
    let fc = json!([{"cycle_id":"beast_tide","region_id":"r1"},{"cycle_id":"sect_tournament","region_id":"r1"}]);
    let wl = d.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    wl.insert("forced_cycles".into(), fc);
    let _ = evg(&mut d, 1540, 1);
    let tour = resolve_player_tournament_challenge(&mut d, pid(1), true, 6161);
    assert!(record_defense_bounty_completed(&mut d, "r1", 6161));
    assert!(tour.ok && tour.player_won && near(d.ledger_gap(), 0.0));
    let mut dsp = world(&[BASE_W]);
    let s4 = dsp.sects.get_mut(sid(4)).unwrap();
    (s4.loyalty, s4.loyalty_state) = (Some(10.0), Some(json!("defiant")));
    dsp.sects.get_mut(sid(2)).unwrap().attitude = Some(json!({"s4":40.0,"s1":-30.0}));
    let mut cnt = OrdMap::new();
    cnt.insert(sid(1), [10, 5, 2, 0, 0]);
    cnt.insert(sid(2), [10, 5, 2, 0, 0]);
    let mut r3 = Rng::from_seed(42);
    let _ = run_s3_sects(&mut dsp, &S3Config::default(), &cnt, 1255, 0, 42, &mut r3).unwrap();
    assert!(dsp.sects.get(sid(4)).unwrap().lord_id.as_deref() == Some("s2"));
    assert!(dsp.sects.get(sid(1)).unwrap().status.as_deref() == Some("active"));
    let q1 = u!(j r#"{"id":"q1","fields":{"status":"active","source":"sect","sect_id":"s5"}}"#);
    dsp.quests.insert("q1".into(), q1);
    let qr = sim_story::quests::reconcile_quest_orphaning(&mut dsp, 5020);
    assert!(!qr.orphaned_ids.is_empty() || !qr.dropped_ids.is_empty());
    let arcs = &g.cast_life_events.courtship_arcs;
    let act: BTreeSet<_> = arcs.iter().flat_map(|a| [&a.actor_a, &a.actor_b]).collect();
    let mut dpm = world(&[BASE_W, PM_EX]);
    let pmr = tick_s8_marriages(&mut dpm, &mut Rng::from_seed(9), &mut ctx(1205, 0, 9, 1));
    flush(&mut dpm, 4820);
    let bad = |(a, b)| [a, b].contains(&pid(6)) || [a, b].contains(&pid(7));
    assert!(act.iter().filter(|s| !s.is_empty()).count() == 24 && !pmr.pairs.into_iter().any(bad));
    let disc = g.session_actions.sections.get("discovery").unwrap();
    assert_eq!(disc.get("corroborate_lt_cost").unwrap().as_i64(), Some(5));
    assert!(near(
        disc.get("debunk_coverage_threshold")
            .unwrap()
            .as_f64()
            .unwrap(),
        0.85
    ));
}
