//! Wave 15 Sub-Lane `3A` mandatory P0/P1 + P2/P3 regression suite (`sim-world`).
//!
//! Covers `RC15-3A-P0-01..03`, `RC15-3A-P1-01..07`, `IC-W15-M2-03`, `IC-W15-M2-08`,
//! and `RC15-3A-P2-01..09` / `RC15-3A-P3-01..05`.

#[path = "common/econ_prune.rs"]
mod common;

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{AuctionId, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    AuctionRecord, FsAssetSource, GameData, GreatProjectRecord, ItemRecord, MarketRecord,
    PersonRecord, PlaceRecord, RegionRecord, SectRecord,
};
use sim_state::{Holder, WorldDb};
use sim_world::auctions::{
    Finalist, LotSettleCtx, auction_bid, auction_enter, auction_pass, cleanup_for_detach,
    great_seat_bidder_pool, select_lot_finalists, settle_lot,
};
use sim_world::economy::{
    EconomyConfig, barter_commit, bulk_sell, economy_config, economy_config_from_gd,
    init_economy_from_gd, market_sell_quote, s1_begin_season, s7_economy, scarcity_factor,
    settle_death, try_s7a_money,
};
use sim_world::provinces::{
    contribute_project, effective_stage, great_projects_sim, init_province_configs_from_gd,
    map_production, raise_abode, s6_abode, s6_provinces, sect_hall,
};

use self::common::{add_artifact, id_or_min, make_sandbox_db, must_parse};

/// Lint-clean unwrap for shared (non-`#[test]`) fixture helpers.
trait Must<T> {
    fn must(self) -> T;
}

impl<T> Must<T> for Option<T> {
    fn must(self) -> T {
        self.unwrap_or_else(|| unreachable!())
    }
}

impl<T, E> Must<T> for Result<T, E> {
    fn must(self) -> T {
        self.unwrap_or_else(|_| unreachable!())
    }
}

fn assert_clean(db: &WorldDb, ctx: &str) {
    assert!(db.ledger_gap().abs() < 1e-5, "{ctx}: {}", db.ledger_gap());
    assert!(db.audit().is_ok(), "{ctx}: {:?}", db.audit());
}

fn load_gd() -> GameData {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(&dir, None)).must()
}

fn mkf<'a>(db: &'a WorldDb, mk: &str, k: &str) -> &'a Value {
    db.markets.get(mk).must().fields.get(k).must()
}

fn f64_at(v: &Value, path: &[&str]) -> f64 {
    path.iter().fold(v, |acc, k| &acc[*k]).as_f64().must()
}

fn set_mk(db: &mut WorldDb, mk: &str, k: &str, v: Value) {
    db.markets.get_mut(mk).must().fields.insert(k.into(), v);
}

fn set_cls(db: &mut WorldDb, cid: &str, v: Value) {
    let m = db.markets.get_mut("mk:s1").must();
    let cs = m.fields.get_mut("classes").must();
    cs.as_object_mut().must().insert(cid.into(), v);
}

fn near(a: f64, b: f64) -> bool {
    (a - b).abs() < 1e-6
}

fn lot(id: &str, iid: ItemId, cons: &str, res: i64) -> Value {
    json!({"lot_id": id, "item_id": iid.to_string(), "consignor_id": cons, "v_appraised": 1000, "reserve": res, "status": "pending"})
}

fn arts3(db: &mut WorldDb) -> [ItemId; 3] {
    std::array::from_fn(|_| add_artifact(db, "auction:c1", 1000.0, 2))
}

fn lots3(ids: [ItemId; 3], cons: [&str; 3], res: [i64; 3]) -> Vec<Value> {
    let mk = |k: usize| lot(&format!("l{}", k + 1), ids[k], cons[k], res[k]);
    (0..3).map(mk).collect()
}

fn insert_auc(db: &mut WorldDb, lots: Vec<Value>, gs: bool, live: Option<Value>) -> AuctionId {
    let aid = AuctionId::from_u32(1).must();
    let mut a = AuctionRecord::default();
    (a.id, a.status) = ("c1".into(), "open".into());
    (a.place_id, a.region_id) = ("l1".into(), "r1".into());
    (a.market_sect_id, a.holder_sect_id) = ("s1".into(), "s1".into());
    (a.is_great_seat, a.fire_season, a.live_state, a.lots) = (gs, 400, live, lots);
    db.auctions.insert_with_id(aid, a);
    aid
}

fn fin(npc: &str, sect: &str, cash_max: i64, wtp_eff: i64) -> Finalist {
    let (npc_id, sect_id) = (npc.into(), sect.into());
    Finalist {
        npc_id,
        sect_id,
        cash_max,
        wtp_eff,
        passed: false,
    }
}

fn budget(sect: &str, v: i64) -> OrdMap<String, i64> {
    let mut b = OrdMap::new();
    b.insert(sect.into(), v);
    b
}

/// `spec` = `"key kind place continent stage standing phase"`.
fn put_gp(db: &mut WorldDb, spec: &str) {
    let f: Vec<&str> = spec.split_whitespace().collect();
    let mut g = GreatProjectRecord::default();
    (g.id, g.kind, g.place_id) = (f[0].into(), f[1].into(), f[2].into());
    g.province_id = if f[2] == "l1" {
        "v1".into()
    } else {
        String::new()
    };
    (g.continent_id, g.stage) = (f[3].parse().must(), f[4].parse().must());
    (g.standing_state, g.work_phase) = (f[5].into(), f[6].into());
    db.great_projects.insert(f[0].into(), g);
}

fn open_proj(db: &mut WorldDb, s1: SectId, when: (i32, u32)) -> bool {
    great_projects_sim::open_sect_project(db, s1, 5e7, 1e4, 5e6, when)
}

fn place(id: &str, kind: &str, region: &str) -> PlaceRecord {
    let mut p = PlaceRecord::default();
    (p.id, p.name, p.region_id) = (id.into(), id.into(), Some(region.into()));
    p.kind = (!kind.is_empty()).then(|| kind.into());
    p
}

fn put_person(db: &mut WorldDb, id: &str, realm: i64, loc: &str) -> PersonId {
    let pid: PersonId = must_parse(id);
    let mut r = PersonRecord::default();
    (r.id, r.alive, r.realm_index) = (id.into(), true, realm);
    r.location_id = Some(loc.into());
    db.upsert_person(pid, r);
    pid
}

fn put_herb(db: &mut WorldDb, raw: u32, owner: &str, val: f64, qty: f64, prot: Option<bool>) {
    let mut it = ItemRecord::default();
    (it.id, it.owner_id) = (format!("i{raw}"), Some(owner.into()));
    (it.kind, it.template_id) = (Some("herb".into()), Some("ngung_khi_thao".into()));
    (it.value, it.qty, it.shelf_protected) = (Some(val), Some(qty), prot);
    db.upsert_item(ItemId::from_u32(raw).must(), it);
}

fn put_mk(db: &mut WorldDb, id: &str, pairs: &[(&str, Value)]) {
    let mut fields = OrdMap::new();
    for (k, v) in pairs {
        fields.insert((*k).into(), v.clone());
    }
    db.markets.insert(
        id.into(),
        MarketRecord {
            id: id.into(),
            fields,
        },
    );
}

fn put_sect(db: &mut WorldDb, id: &str) -> SectId {
    let sid: SectId = must_parse(id);
    let mut s = SectRecord::default();
    (s.id, s.name, s.status) = (id.into(), id.into(), Some("active".into()));
    s.dials = Some(json!({"openness": 2}));
    db.sects.insert_with_id(sid, s);
    sid
}

fn prep_raw(db: &mut WorldDb, cfg: &EconomyConfig, s_def: f64) {
    put_mk(db, "mk_calibration", &[]);
    set_mk(db, "mk:s1", "crafted", json!({}));
    let _ = s7_economy(db, cfg, None);
    let m = db.markets.get_mut("mk:s1").must();
    if let Some(cs) = m.fields.get_mut("classes").and_then(Value::as_object_mut) {
        let defs = [
            ("s", s_def),
            ("p", 1.0),
            ("bs", 1.0),
            ("d_scale", 1.0),
            ("cover", 1.5),
        ];
        for o in cs.values_mut().filter_map(Value::as_object_mut) {
            for (k, v) in defs {
                o.insert(k.into(), json!(v));
            }
            o.insert("pool".into(), json!({}));
        }
    }
    m.fields.shift_remove("shortage_streaks");
    m.fields.shift_remove("shortage_logged_season");
}

fn econ_setup(with_player: bool, s_def: f64) -> (WorldDb, Option<PersonId>, SectId, EconomyConfig) {
    init_economy_from_gd(&load_gd());
    let (mut db, p_opt, _p2, _p3, s1, _l1) = make_sandbox_db(with_player);
    let mut cfg = economy_config().clone();
    cfg.links.enabled = false;
    s1_begin_season(&mut db, 100, 0, 400);
    prep_raw(&mut db, &cfg, s_def);
    (db, p_opt, s1, cfg)
}

#[test]
fn rc15_3a_p0_01_npc_death_preserves_player_live_auction() {
    let (mut db, p_opt, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p1 = p_opt.unwrap();
    let p99 = put_person(&mut db, "p99", 2, "l1");
    db.ledger.seed_balance(&Holder::Npc(p99), 500.0);
    db.ledger.seed_balance(&Holder::Player, 20_000.0);
    let ids = arts3(&mut db);
    let live = json!({"active": true, "lot_idx": 0, "leader_id": "p1", "current_bid": 900, "player_passed": false, "bidders": [], "sect_budgets_rem": {}, "log": []});
    let lots = lots3(ids, ["", "p99", "p1"], [800, 700, 700]);
    let aid = insert_auc(&mut db, lots, false, Some(live));
    s1_begin_season(&mut db, 103, 3, 415);

    let _ = cleanup_for_detach(&mut db, p99);
    let a1 = db.auctions.get(aid).unwrap();
    let lv = a1.live_state.as_ref().unwrap();
    assert!(a1.status == "open" && lv["active"] == true);
    assert_eq!(lv["leader_id"].as_str(), Some("p1"));
    assert_eq!(a1.lots[1]["status"].as_str(), Some("cancelled"));
    assert_eq!(
        db.items.get(ids[1]).unwrap().owner_id.as_deref(),
        Some("p99")
    );

    let _ = cleanup_for_detach(&mut db, p1);
    let a2 = db.auctions.get(aid).unwrap();
    assert_eq!(a2.status.as_str(), "settled");
    assert_eq!(a2.settled_season, Some(415));
    assert_eq!(a2.lots[0]["winner_id"].as_str(), Some("p1"));
    assert_eq!(db.items.get(ids[0]).unwrap().auction_bought_s, Some(415));
    assert_clean(&db, "p0_01");
}

#[test]
fn rc15_3a_p0_02_settle_lot_dead_winner_and_dead_consignor() {
    let (mut db, p_opt, p2, p3, s1, _l1) = make_sandbox_db(true);
    let p1 = p_opt.unwrap();
    let ids = arts3(&mut db);
    let lots = lots3(ids, ["p1", "p3", "p3"], [600, 600, 600]);
    let aid = insert_auc(&mut db, lots, false, None);
    db.ledger.seed_balance(&Holder::Sect(s1), 20_000.0);
    db.ledger.seed_balance(&Holder::Player, 10_000.0);
    for pid in [p2, p3] {
        let _ = db.set_person_alive(pid, false);
        let _ = settle_death(&mut db, economy_config(), pid, None, false);
    }
    s1_begin_season(&mut db, 100, 0, 400);

    let sect0 = db.ledger.balance(&Holder::Sect(s1));
    let dead_w = fin("p2", "s1", 0, 1000);
    let mut budgets = budget("s1", 5000);
    let (sect_budgets_rem, player_id) = (&mut budgets, Some(p1));
    let mut ctx = LotSettleCtx {
        s_abs: 400,
        sect_budgets_rem,
        player_id,
        player_present: true,
    };
    let r0 = settle_lot(&mut db, aid, 0, Some(&dead_w), 800, &mut ctx);
    assert_eq!(r0.status, "unsold");
    assert_eq!(db.ledger.balance(&Holder::Sect(s1)), sect0);
    assert_ne!(
        db.items.get(ids[0]).unwrap().owner_id.as_deref(),
        Some("p2")
    );

    let live_pl = fin("p1", "", 10_000, 900);
    let r1 = settle_lot(&mut db, aid, 1, Some(&live_pl), 800, &mut ctx);
    assert_eq!(r1.status, "sold");
    assert_eq!(db.ledger.balance(&Holder::Npc(p3)), 0.0);

    let live = json!({"active": true, "lot_idx": 2, "leader_id": "p2", "current_bid": 700, "player_passed": false, "bidders": [dead_w], "sect_budgets_rem": {"s1": 5000}, "log": []});
    db.auctions.get_mut(aid).unwrap().live_state = Some(live);
    let b = auction_bid(&mut db, p1, "c1", 800, 400);
    assert!(!b.ok && b.reason == "lot_closed");
    let lot2 = &db.auctions.get(aid).unwrap().lots[2];
    assert_eq!(lot2["status"].as_str(), Some("cancelled"));
    assert_clean(&db, "p0_02");
}

#[test]
fn rc15_3a_p0_03_permanent_gp_immune_to_negative_pending_upkeep() {
    init_province_configs_from_gd(&load_gd());
    let (mut db, _p, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    put_gp(&mut db, "gp_p tinh_that l1 1 2 intact completed");
    put_gp(&mut db, "gp_u tu_linh_dai_tran l1 2 2 intact completed");
    put_gp(&mut db, "gp_a tu_linh_dai_tran l2 3 1 intact completed");
    db.great_projects.get_mut("gp_a").unwrap().owner_player_id = Some("p1".into());
    db.upsert_place(id_or_min(2), place("l2", "abode", "r1"));

    for s in 0..6u32 {
        for k in ["gp_p", "gp_u"] {
            db.great_projects.get_mut(k).unwrap().pending_upkeep = Some(json!(-1));
        }
        let _ = great_projects_sim::season_step(&mut db, 100 + (s / 4) as i32, s % 4);
    }
    let p = db.great_projects.get("gp_p").unwrap();
    let got = (
        p.standing_state.as_str(),
        p.unpaid_seasons,
        p.stage,
        effective_stage(p),
    );
    assert_eq!(got, ("intact", 0, 2, 2));
    let u = db.great_projects.get("gp_u").unwrap();
    assert!(u.standing_state == "unpaid" && u.stage < 2);
    assert_eq!(db.great_projects.get("gp_a").unwrap().stage, 0);
}

#[test]
fn rc15_3a_p1_01_grow_minor_sites_exact_json_tables_and_demotion() {
    init_province_configs_from_gd(&load_gd());
    let (mut db, _p, _p2, _p3, _s1, l1) = make_sandbox_db(false);
    let v1: ProvinceId = id_or_min(1);
    for (raw, id, kind, dens, site) in [
        (
            1,
            "l1",
            "mine",
            1.6,
            json!({"kind": "ore", "resource": "tinh_thiet", "grade": "minor", "base_output": 6.25, "reserve": 187.5, "reserve_max": 375.0}),
        ),
        (
            2,
            "l2",
            "beast_lair",
            1.6,
            json!({"kind": "beast", "resource": "yeu_cot", "grade": "minor", "base_output": 40.0, "reserve": 1200.0, "reserve_max": 2400.0}),
        ),
        (
            3,
            "l3",
            "hot_spring",
            1.3,
            json!({"kind": "herb", "resource": "linh_tuyen_thuy", "grade": "minor", "base_output": 3.53, "reserve": 100.0, "reserve_max": 211.88}),
        ),
    ] {
        let mut p = place(id, kind, "r1");
        (p.province_id, p.density) = (Some("v1".into()), Some(0.9));
        p.qi = Some(json!({"land_density": dens}));
        (p.site_grade, p.site) = (Some(json!("minor")), Some(site));
        db.upsert_place(id_or_min(raw), p);
    }
    let prov = db.provinces.get_mut(v1).unwrap();
    prov.places = vec!["l1".into(), "l2".into(), "l3".into()];
    prov.buildings = Some(json!({
        "mine_works": {"id": "mine_works", "kind": "mine_works", "level": 4, "target": 5, "state": "building", "left": 2, "unpaid": 0},
        "hunting_lodge": {"id": "hunting_lodge", "kind": "hunting_lodge", "level": 3, "state": "active", "unpaid": 0},
        "spirit_fields": {"id": "spirit_fields", "kind": "spirit_fields", "level": 4, "state": "active", "unpaid": 0}
    }));
    let _ = s6_provinces(&mut db, 1, 100, "w15_grow");

    let want = [
        (1, "large", 1000.0, 60_000.0),
        (2, "small", 400.0, 24_000.0),
    ];
    for (raw, grade, out, rmax) in want.into_iter().chain([(3, "medium", 141.25, 8475.0)]) {
        let pl = db.places.get(id_or_min::<PlaceId>(raw)).unwrap();
        let s = pl.site.as_ref().unwrap();
        assert_eq!(s["grade"].as_str(), Some(grade));
        assert!(near(f64_at(s, &["base_output"]), out));
        assert!(near(f64_at(s, &["reserve_max"]), rmax));
    }
    let ruined = json!({"mine_works": {"id": "mine_works", "kind": "mine_works", "level": 4, "state": "ruined", "ruined": true}});
    db.provinces.get_mut(v1).unwrap().buildings = Some(ruined);
    let _ = s6_provinces(&mut db, 2, 100, "w15_grow");
    let d1 = db.places.get(l1).unwrap().site.as_ref().unwrap();
    assert_eq!(d1["grade"].as_str(), Some("minor"));
    assert!(near(f64_at(d1, &["base_output"]), 6.25));
}

#[test]
fn rc15_3a_p1_02_tally_halls_updates_and_clears_sect_and_region_halls() {
    init_province_configs_from_gd(&load_gd());
    let (mut db, _p, _p2, _p3, s1, _l1) = make_sandbox_db(false);
    let (v1, r1): (ProvinceId, RegionId) = (id_or_min(1), must_parse("r1"));
    let prov = db.provinces.get_mut(v1).unwrap();
    prov.places = vec!["l1".into()];
    prov.buildings = Some(json!({
        "alchemy_hall": {"id": "alchemy_hall", "kind": "alchemy_hall", "level": 3, "state": "active", "unpaid": 0},
        "scripture_pavilion": {"id": "scripture_pavilion", "kind": "scripture_pavilion", "level": 2, "state": "unpaid", "unpaid": 2}
    }));
    let _ = s6_provinces(&mut db, 1, 100, "w15_halls");
    let halls = |db: &WorldDb| {
        let a = sect_hall(db, "s1", "alchemy_hall");
        (a, sect_hall(db, "s1", "scripture_pavilion"))
    };
    assert_eq!(halls(&db), (3, 2));
    let rh = db.regions.get(r1).unwrap().halls.as_ref().unwrap();
    assert_eq!(rh["alchemy_hall"].as_i64(), Some(3));
    let sh = db.sects.get(s1).unwrap().halls.as_ref().unwrap();
    assert_eq!(sh["alchemy_hall"].as_i64(), Some(3));

    db.provinces.get_mut(v1).unwrap().buildings = Some(json!({
        "alchemy_hall": {"id": "alchemy_hall", "kind": "alchemy_hall", "level": 3, "state": "unpaid", "unpaid": 1},
        "scripture_pavilion": {"id": "scripture_pavilion", "kind": "scripture_pavilion", "level": 2, "state": "ruined", "ruined": true}
    }));
    let _ = s6_provinces(&mut db, 2, 100, "w15_halls");
    assert_eq!(halls(&db), (0, 0));
    let rh2 = db.regions.get(r1).unwrap().halls.as_ref().unwrap();
    assert!(rh2.as_object().unwrap().is_empty());
}

#[test]
fn rc15_3a_p1_03_consigned_fee_self_sub_accounting() {
    let (mut db, _p, p2, _p3, s1, _l1) = make_sandbox_db(true);
    let iid = add_artifact(&mut db, "auction:c1", 1000.0, 2);
    let aid = insert_auc(&mut db, vec![lot("l1", iid, "p3", 800)], false, None);
    db.ledger.seed_balance(&Holder::Npc(p2), 0.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 20_000.0);
    s1_begin_season(&mut db, 100, 0, 400);

    let winner = fin("p2", "s1", 0, 1000);
    let mut budgets = budget("s1", 3000);
    let (sect_budgets_rem, player_id) = (&mut budgets, db.ledger.player_id());
    let mut ctx = LotSettleCtx {
        s_abs: 400,
        sect_budgets_rem,
        player_id,
        player_present: true,
    };
    let r = settle_lot(&mut db, aid, 0, Some(&winner), 800, &mut ctx);
    let got = (
        r.status.as_str(),
        r.hammer,
        r.fee_eff,
        r.s_part,
        r.seller_net,
    );
    assert_eq!(got, ("sold", 800, 80, 800, 720));
    assert_eq!(
        (r.legs, budgets.get("s1").copied()),
        ([0, 720, 0, 80], Some(2200))
    );
    let fee_income = db.sects.get(s1).unwrap().auction_fee_income;
    assert_eq!(fee_income.unwrap_or(0.0), 0.0);
    assert_clean(&db, "p1_03");
}

#[test]
fn rc15_3a_p1_04_crafted_military_shares_fill_throttling_and_plan_ref() {
    let (mut db, _p, s1, cfg) = econ_setup(false, 0.0);
    // `RC18-3A-03`: `artifact2` maps to Luyện Khí (`rl 0`), so seed a `realm_index = 0` cultivator.
    put_person(&mut db, "p9", 0, "l1");
    let tal2_mu = sim_world::economy::goods::goods_catalogue()
        .map_or(1.0, |c| c.crafted_mu("talisman2"))
        .max(0.1);
    let half = 25.0 / (cfg.crafted.ps.max(0.1) * tal2_mu);
    for (cid, kind, s) in [
        ("herb1", "herb", half),
        ("herb3", "herb", 200.0),
        ("beast1", "beast", half),
        ("ore1", "ore", 200.0),
    ] {
        let v = json!({"kind": kind, "p": 1.0, "s": s, "bs": 1.0, "d_scale": 1.0});
        set_cls(&mut db, cid, v);
    }
    let sect = db.sects.get_mut(s1).unwrap();
    (sect.mil_hist, sect.spend) = (Some(json!([1000.0])), Some(json!({"military": 1000.0})));
    let crafted = json!({
        "talisman2": {"kind": "talisman", "p": 1.0, "s": 50.0, "plan": 100.0, "plan_ref": 40.0, "d_min": 10.0},
        "artifact2": {"kind": "artifact", "p": 1.0, "s": 50.0, "plan": 40.0, "plan_ref": 40.0, "d_min": 10.0},
        "pill5": {"kind": "pill", "p": 1.0, "s": 50.0, "plan": 20.0, "plan_ref": 40.0, "d_min": 50.0}
    });
    set_mk(&mut db, "mk:s1", "crafted", crafted);
    let _ = s7_economy(&mut db, &cfg, None);
    let cr = mkf(&db, "mk:s1", "crafted");
    assert!(near(f64_at(cr, &["talisman2", "d"]), 50.0));
    assert!(near(f64_at(cr, &["artifact2", "d"]), 100.0));
    assert!(near(f64_at(cr, &["talisman2", "out"]), 50.0));
    assert!(near(f64_at(cr, &["pill5", "plan_ref"]), 38.0));

    let s2 = db.sects.get_mut(s1).unwrap();
    (s2.mil_hist, s2.spend) = (None, Some(json!({"military": 0.0})));
    let _ = s7_economy(&mut db, &cfg, None);
    let cr2 = mkf(&db, "mk:s1", "crafted");
    assert_eq!(f64_at(cr2, &["talisman2", "d"]), 0.0);
    assert_eq!(f64_at(cr2, &["artifact2", "d"]), 0.0);
}

#[test]
fn rc15_3a_p1_05_formula_e_shortage_recovery_respects_delta() {
    let (mut db, _p, _s1, cfg) = econ_setup(false, 5000.0);
    let herb = json!({"kind": "herb", "p": 3.0, "s": 5000.0, "bs": 1.0, "d_scale": 1.0, "cover": 2.0, "supply_last": 100.0});
    set_cls(&mut db, "herb1", herb);
    let pill = json!({"pill2": {"kind": "pill", "p": 2.5, "s": 5000.0, "plan": 100.0, "out": 100.0, "cover": 2.0, "d_min": 10.0}});
    set_mk(&mut db, "mk:s1", "crafted", pill);
    let _ = s7_economy(&mut db, &cfg, None);
    assert!(near(
        f64_at(mkf(&db, "mk:s1", "classes"), &["herb1", "p"]),
        2.4
    ));
    let pill_p = f64_at(mkf(&db, "mk:s1", "crafted"), &["pill2", "p"]);
    // `RC16-3A-P3-03` quantizes persisted market prices to 4 decimals (`round(2.5 / 1.15 * 1e4) / 1e4 = 2.1739`).
    assert!(near(
        pill_p,
        ((2.5 / 1.15) * 10_000.0_f64).round() / 10_000.0
    ));
}

#[test]
fn rc15_3a_p1_06_draw_inputs_throttles_crafted_and_post_tick_hooks() {
    let (mut db, p_opt, s1, cfg) = econ_setup(true, 0.0);
    let p1 = p_opt.unwrap();
    let herb = json!({"kind": "herb", "p": 2.0, "s": 0.0, "bs": 1.0, "d_scale": 1.0, "supply_last": 0.0, "pool": {}});
    set_cls(&mut db, "herb1", herb);
    let p1_cr = json!({"pill1": {"kind": "pill", "p": 1.0, "s": 10.0, "plan": 40.0, "plan_ref": 40.0, "d_min": 10.0}});
    set_mk(&mut db, "mk:s1", "crafted", p1_cr.clone());
    let ex = &mut db.people.get_mut(p1).unwrap().extras;
    ex.insert("thien_xu_heat".into(), json!(3));
    ex.insert("thien_xu_heat_last_decay_year".into(), json!(99));
    let _ = s7_economy(&mut db, &cfg, None);

    let pill1 = &mkf(&db, "mk:s1", "crafted")["pill1"];
    assert_eq!(
        (pill1["fill"].as_f64(), pill1["out"].as_f64()),
        (Some(0.0), Some(0.0))
    );
    let heat = db.people.get(p1).unwrap().extras.get("thien_xu_heat");
    assert_eq!(heat.and_then(Value::as_i64), Some(2));
    let streaks = mkf(&db, "mk:s1", "shortage_streaks");
    assert_eq!(streaks["herb1"].as_i64(), Some(1));
    assert!(db.markets.contains_key("mk_world_shares"));
    let s1_ex = &db.sects.get(s1).unwrap().extras;
    assert!(s1_ex.contains_key("local_price_index"));

    let herb_ok = json!({"kind": "herb", "p": 1.0, "s": 200.0, "bs": 1.0, "d_scale": 1.0, "supply_last": 0.0, "pool": {"ngung_khi_thao": 200.0}});
    set_cls(&mut db, "herb1", herb_ok);
    set_mk(&mut db, "mk:s1", "crafted", p1_cr);
    let _ = s7_economy(&mut db, &cfg, None);
    let ok = &mkf(&db, "mk:s1", "crafted")["pill1"];
    assert!(near(f64_at(ok, &["fill"]), 1.0) && near(f64_at(ok, &["out"]), 40.0));
    let pool_path = ["herb1", "pool", "ngung_khi_thao"];
    assert!(f64_at(mkf(&db, "mk:s1", "classes"), &pool_path) < 150.0);
}

#[test]
fn rc15_3a_p1_07_settle_death_empty_market_sect_falls_back_to_burn() {
    let (mut db, _p, _p2, p3, _s1, _l1) = make_sandbox_db(false);
    set_mk(&mut db, "mk:s1", "sect_id", json!(""));
    db.ledger.seed_balance(&Holder::Npc(p3), 500.0);
    let _ = db.set_person_alive(p3, false);
    s1_begin_season(&mut db, 100, 0, 400);
    let settled = settle_death(&mut db, economy_config(), p3, None, false);
    assert!(near(settled, 500.0));
    assert_eq!(db.ledger.balance(&Holder::Npc(p3)), 0.0);
    assert_clean(&db, "p1_07");
}

#[test]
fn rc15_3a_p2_p3_provinces_and_abode_invariants() {
    let gd = load_gd();
    init_province_configs_from_gd(&gd);
    let (mut db, p_opt, p2, _p3, s1, l1) = make_sandbox_db(true);
    let p1 = p_opt.unwrap();

    let _ = db.set_person_alive(p2, false);
    let _ = settle_death(&mut db, economy_config(), p2, None, false);
    put_gp(&mut db, "gp_c dan_lo l1 1 0 unbuilt idle");
    assert!(contribute_project(&mut db, "gp_c", p2, 100.0).is_err());
    assert_eq!(db.great_projects.get("gp_c").unwrap().work_phase, "idle");

    db.great_projects.clear();
    put_gp(&mut db, "l1 tinh_that l1 1 3 intact completed");
    let d = db.great_projects.get_mut("l1").unwrap();
    (d.refinement, d.founder_sect_id) = (1, Some("s1".into()));
    db.ledger.seed_balance(&Holder::Sect(s1), 50_000_000.0);
    assert!(open_proj(&mut db, s1, (100, 0)));
    assert_eq!(db.great_projects.get("l1").unwrap().work_mode, "refinement");

    let g = db.great_projects.get_mut("l1").unwrap();
    (g.work_phase, g.work_mode) = ("completed".into(), String::new());
    put_gp(&mut db, "l2 dan_lo l1 2 1 unpaid idle");
    let u = db.great_projects.get_mut("l2").unwrap();
    (u.province_id, u.founder_sect_id) = ("v2".into(), Some("s1".into()));
    assert!(!open_proj(&mut db, s1, (100, 1)));

    let pl = db.places.get_mut(l1).unwrap();
    pl.kind = Some("abode".into());
    pl.qi = Some(json!({"abode": {"owner": "p1", "grade": 2, "state": "claimed", "pending": 0}}));
    let pp = db.people.get_mut(p1).unwrap();
    (pp.realm_index, pp.home_id, pp.abode_grade) = (3, Some("l1".into()), Some(1));
    db.ledger.seed_balance(&Holder::Player, 500_000.0);
    s1_begin_season(&mut db, 100, 1, 401);
    assert_eq!(raise_abode(&mut db, p1, "l1").unwrap(), 3);

    let mut ruin = place("l9", "abode", "r1");
    (ruin.region_id, ruin.hidden, ruin.tile) = (None, Some(true), Some(json!([99, 99])));
    db.upsert_place(id_or_min(9), ruin);
    let _ = s6_abode(&gd, &mut db, "w15_abode", 401);
    assert_clean(&db, "p2_p3_provinces");
}

#[test]
fn rc15_3a_p2_p3_auctions_economy_and_defaults() {
    let gd = load_gd();
    init_economy_from_gd(&gd);
    let ec = economy_config_from_gd(&gd);
    let mp = map_production::map_production_config_from_gd(&gd);
    assert_eq!((mp.settle_reach, mp.reserve_seasons), (15, 60.0));
    let sw = &ec.showcase.category_weights;
    assert_eq!((sw.get("artifact"), sw.get("treasure")), (Some(&40), None));
    let hw = &ec.auction.house_category_weights;
    let got = (
        hw.get("artifact"),
        hw.get("insect_brood"),
        hw.get("max_uses_pill"),
    );
    assert_eq!(got, (Some(&34), Some(&5), None));

    let (mut db, p_opt, p2, p3, s1, _l1) = make_sandbox_db(true);
    let p1 = p_opt.unwrap();
    let mut r2 = RegionRecord::default();
    (r2.id, r2.name, r2.places) = ("r2".into(), "North".into(), vec!["l2".into()]);
    db.regions.insert_with_id(must_parse("r2"), r2);
    db.upsert_place(id_or_min(2), place("l2", "", "r2"));
    let p_ht = put_person(&mut db, "p20", 4, "l2");
    db.ledger.seed_balance(&Holder::Npc(p_ht), 200_000.0);
    assert!(great_seat_bidder_pool(&db, "r1", "s1", None).contains(&p_ht));

    db.people.get_mut(p2).unwrap().sect_rank = Some("truong_lao".into());
    db.ledger.seed_balance(&Holder::Npc(p2), 0.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 50_000.0);
    let h_iid = add_artifact(&mut db, "auction:c1", 1000.0, 2);
    let aid = insert_auc(&mut db, vec![lot("lh", h_iid, "", 600)], true, None);
    let mut budgets = budget("s1", 5000);
    let auc_ref = db.auctions.get(aid).unwrap();
    let fins = select_lot_finalists(&db, auc_ref, &auc_ref.lots[0], &budgets);
    assert!(!fins.iter().any(|f| f.npc_id == "p2"));
    let host_e = fin("p2", "s1", 0, 1000);
    s1_begin_season(&mut db, 100, 0, 400);
    let (sect_budgets_rem, player_id) = (&mut budgets, Some(p1));
    let mut ctx = LotSettleCtx {
        s_abs: 400,
        sect_budgets_rem,
        player_id,
        player_present: true,
    };
    let rh = settle_lot(&mut db, aid, 0, Some(&host_e), 800, &mut ctx);
    assert_eq!(rh.status, "unsold");

    let sword = add_artifact(&mut db, "p1", 1200.0, 2);
    db.items.get_mut(sword).unwrap().base = Some("sword".into());
    assert!(barter_commit(&mut db, p1, p2, &[sword], &[], 0, 0).ok);
    let eq = db.people.get(p2).unwrap().equipped.as_ref().unwrap();
    let sword_s = sword.to_string();
    assert!(
        eq.as_array()
            .unwrap()
            .iter()
            .any(|v| v.as_str() == Some(&sword_s))
    );

    put_sect(&mut db, "s2");
    let s2_cls =
        json!({"herb1": {"kind": "herb", "pool": {"ngung_khi_thao": 99.0, "tu_huyet_hoa": 1.0}}});
    let s2_base = [
        ("id", json!("mk:s2")),
        ("sect_id", json!("s2")),
        ("regions", json!(["r2"])),
    ];
    put_mk(
        &mut db,
        "mk:s2",
        &[s2_base.as_slice(), &[("classes", s2_cls)]].concat(),
    );
    let s1_cls =
        json!({"herb1": {"kind": "herb", "pool": {"ngung_khi_thao": 1.0, "tu_huyet_hoa": 99.0}}});
    set_mk(&mut db, "mk:s1", "classes", s1_cls);
    assert!(scarcity_factor(&db, "mk:s1", "ngung_khi_thao") > 1.25);

    put_herb(&mut db, 770, "p1", 12.1, 10.0, None);
    let herb_d =
        json!({"herb1": {"kind": "herb", "p": 1.0, "d": 1_000_000.0, "d_last": 1_000_000.0}});
    set_mk(&mut db, "mk:s1", "classes", herb_d);
    assert_eq!(market_sell_quote(&db, p1, "l1", "i770", 10).unwrap(), 100);

    put_herb(&mut db, 771, "p3", 10.0, 2.0, Some(true));
    let sp = bulk_sell(&mut db, p3, "l1", "ngung_khi_thao", 1, 10.0);
    assert!(!sp.ok && sp.reason == "npc_trade_banned");

    // P2-04 & P2-05: mk:s1 is the sole market and the zero-prod tax stays on s1. The site holder
    // is a fresh 0-balance sect `s3` (not the 50k-seeded sandbox `s2`), so any leak is exact.
    db.markets.shift_remove("mk:s2");
    let s3 = put_sect(&mut db, "s3");
    let pl1 = db.places.get_mut(id_or_min(1)).unwrap();
    (pl1.site, pl1.herb_site, pl1.holder) = (None, None, Some(json!("s3")));
    set_mk(&mut db, "mk:s1", "turnover_player", json!(1000.0));
    db.sects.get_mut(s1).unwrap().works_saving = Some(json!(400.0));
    assert_eq!(db.ledger.balance(&Holder::Sect(s3)), 0.0);
    let _ = try_s7a_money(&mut db, economy_config(), 100, 0, None).expect("try_s7a_money");
    assert_eq!(db.ledger.balance(&Holder::Sect(s3)), 0.0);

    put_mk(
        &mut db,
        "mk:s2",
        &[s2_base.as_slice(), &[("classes", json!({}))]].concat(),
    );
    let links = json!([{"a": "mk:s1", "b": "mk:s2", "d": 999.0}]);
    put_mk(&mut db, "mk_links", &[("links", links)]);
    let _ = s7_economy(&mut db, economy_config(), None);
    assert!(
        db.markets
            .get("mk_links")
            .unwrap()
            .fields
            .contains_key("sig")
    );

    let _ = auction_enter(&mut db, p1, "c999");
    let _ = auction_pass(&mut db, p1, "c999", 400);
    assert_clean(&db, "p2_p3_auctions_economy");
}
