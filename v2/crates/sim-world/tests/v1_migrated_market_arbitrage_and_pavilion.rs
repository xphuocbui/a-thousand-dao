//! Wave 15 M11 (`sim-world`): Market anti-arbitrage, Pavilion desk/vault, stock bans,
//! Economy A-L2, TradeGoods B-D, CraftEconomy, Auctions, Barter, Decay & `AC-ID-90`.
//! Migrates all 12 v1 GdUnit4 suites in `R8_T01_v1_test_gap.md` § M11.

use std::{collections::BTreeSet, io::Read, path::PathBuf, sync::OnceLock};

use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use sim_core::*;
use sim_data::*;
use sim_rules::{crafting::alchemy::*, interaction_rules::*};
use sim_state::{Holder, MarketKey, WorldDb, import_godot_json_save, parse_prefixed_id};
use sim_world::demographics::{DeathRequest, npc_death};
use sim_world::economy::{goods::*, outbound::*, *};
use sim_world::{auctions::*, provinces::*, pruning::*, sects::treasury_stock_for};

fn real_gd() -> &'static GameData {
    static GD: OnceLock<GameData> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let gd = ok(GameData::load(&FsAssetSource::new(&dir, None)).ok());
        init_economy_from_gd(&gd);
        init_province_configs_from_gd(&gd);
        gd
    })
}

fn ok<T>(o: Option<T>) -> T {
    o.unwrap_or_else(|| unreachable!())
}
fn id<T: IdKey>(n: u32) -> T {
    ok(T::from_raw(n))
}
fn j<T: DeserializeOwned>(v: Value) -> T {
    ok(serde_json::from_value(v).ok())
}
fn near(a: f64, b: f64, e: f64) -> bool {
    (a - b).abs() < e
}
fn fv(v: &Value) -> f64 {
    ok(v.as_f64())
}

struct W {
    db: WorldDb,
    p1: PersonId,
    p2: PersonId,
    s1: SectId,
    s2: SectId,
}

impl W {
    fn new(op: i64, pbal: f64) -> Self {
        let _ = real_gd();
        let mut db = WorldDb::new();
        let (s1, s2, p1, p2) = (id(1), id(2), id(1), id(2));
        let r1 = json!({"id":"r1","holder":"s1","places":["l1","l2","l3"],"price_index":{"ore1":1,"herb1":1,"pill1":1,"pill2":1,"talisman4":1,"artifact3":1}});
        let r2 = json!({"id":"r2","holder":"s2","places":["l4"],"price_index":{"ore1":1,"herb1":1,"pill1":1,"pill2":1,"talisman4":1,"artifact3":1}});
        db.regions.insert_with_id(id(1), j(r1));
        db.regions.insert_with_id(id(2), j(r2));
        let l1 = json!({"id":"l1","name":"P1","kind":"great_seat","market":true,"region_id":"r1","holder":"s1","sect_id":"s1","tile":[10,10],"density":1.4});
        let l2 = json!({"id":"l2","name":"P2","kind":"city","market":true,"region_id":"r1","holder":"s1","sect_id":"s1","tile":[15,10],"density":1.4});
        let l3 = json!({"id":"l3","name":"P3","kind":"village","market":true,"region_id":"r1","holder":"s1","sect_id":"s1","tile":[20,10],"density":1.4});
        let l4 = json!({"id":"l4","name":"P4","kind":"great_seat","market":true,"region_id":"r2","holder":"s2","sect_id":"s2","tile":[60,10],"density":1.4});
        for (n, v) in [(1, l1), (2, l2), (3, l3), (4, l4)] {
            db.upsert_place(id(n), j(v));
        }
        let d1 = json!({"id":"s1","key":"lac_ha","name":"S1","kind":"great","status":"active","state":"steady","hq_place_id":"l1","regions":["r1"],"levels":{"holdings":4,"institutions":4,"military":4,"trade":4},"dials":{"openness":op,"tax":2}});
        let d2 = json!({"id":"s2","key":"thanh_van","name":"S2","kind":"great","status":"active","state":"steady","hq_place_id":"l4","regions":["r2"],"levels":{"holdings":4,"institutions":4,"military":6,"trade":4},"dials":{"openness":2,"tax":2}});
        db.upsert_sect(s1, j(d1));
        db.upsert_sect(s2, j(d2));
        let v1 = json!({"id":"p1","name":"N1","alive":true,"is_player":true,"realm_index":2,"location_id":"l1","attitude":0,"thien_phu":{"mi_luc":50.0}});
        let v2 = json!({"id":"p2","name":"N2","alive":true,"realm_index":2,"location_id":"l1","attitude":35,"sect_id":"s1","sect_rank":"truong_lao"});
        db.upsert_person(p1, j(v1));
        db.upsert_person(p2, j(v2));
        let cls = json!({"ore1":{"kind":"ore","p":1.0,"s":3000.0,"d":400.0,"d_min":50.0,"bs":1.0,"d_scale":1.0,"pool":{"tinh_thiet":3000.0}},"herb1":{"kind":"herb","p":1.0,"s":2000.0,"d":500.0,"d_min":50.0,"bs":1.0,"d_scale":1.0,"pool":{"ngung_khi_thao":2000.0,"hoa_linh_chi":1000.0}}});
        let cr = json!({"pill1":{"kind":"pill","tier":1,"p":1.0,"s":600.0,"d":600.0,"d_min":50.0,"out":100.0},"pill2":{"kind":"pill","tier":2,"p":1.0,"s":1200.0,"d":1200.0,"d_min":150.0,"out":200.0},"talisman4":{"kind":"talisman","tier":4,"p":1.0,"s":4000.0,"d":4000.0,"d_min":500.0,"out":400.0},"artifact3":{"kind":"artifact","tier":3,"p":1.0,"s":5000.0,"d":5000.0,"d_min":1000.0,"out":500.0}});
        for (mk, sid, hub, rid) in [("mk:s1", "s1", "l1", "r1"), ("mk:s2", "s2", "l4", "r2")] {
            let v = json!({"id":mk,"sect_id":sid,"hub_place_id":hub,"primary_market_place_id":hub,"pool_start_of_season":pbal,"turnover_player":0.0,"season":1,"player":{},"fill":[1.0,1.0,1.0,1.0,1.0],"regions":{rid:{"acc":1.0,"d_r":{"ore1":425.0,"herb1":1000.0}}},"classes":cls,"crafted":cr});
            let mut rec = MarketRecord::default();
            (rec.id, rec.fields) = (mk.into(), j(v));
            db.markets.insert(mk.into(), rec);
        }
        db.markets.insert("mk_calibration".into(), j(json!({})));
        let l = &mut db.ledger;
        l.set_player_id_raw(Some(p1));
        l.seed_balance(&Holder::Player, 200_000.0);
        l.seed_balance(&Holder::Npc(p2), 20_000.0);
        for (s, k) in [(s1, "s1"), (s2, "s2")] {
            l.seed_balance(&Holder::Sect(s), 80_000.0);
            l.seed_balance(&Holder::Pool(MarketKey(k.into())), pbal);
        }
        l.seed_balance(&Holder::Stash(MarketKey("s1".into())), 5_000.0);
        db.next_ids = j(json!({"items":100,"auctions":10,"events":10}));
        s1_begin_season(&mut db, 1200, 0, 4800);
        Self { db, p1, p2, s1, s2 }
    }
    fn chk(&self, c: &str) {
        let d = &self.db;
        assert!(d.ledger_gap().abs() < 1e-5 && d.audit().is_ok(), "{c}");
        assert!(d.ledger.check_escrow_invariant().is_ok(), "{c}");
    }
    fn add(&mut self, v: Value) -> ItemId {
        let (iid, mut r): (ItemId, ItemRecord) = (id(self.db.alloc_id("items")), j(v));
        r.id = iid.to_string();
        self.db.upsert_item(iid, r);
        iid
    }
    fn art(&mut self, o: &str, t: i64, g: i64, v: f64, u: bool) -> ItemId {
        let raw = json!({"owner_id":o,"kind":"artifact","name":"Phi Kiếm","base":"phi_kiem","element":"kim","tier":t,"grade":g,"qty":1.0});
        let (iid, mut r): (ItemId, ItemRecord) = (id(self.db.alloc_id("items")), j(raw));
        let ov = (v > 0.0).then_some(v);
        (r.id, r.value, r.v_q0) = (iid.to_string(), ov, ov);
        (r.unique, r.named) = (u.then_some(true), u.then(|| "u_pk".into()));
        self.db.upsert_item(iid, r);
        iid
    }
    fn npc(&mut self, n: u32, rlm: i64, loc: &str, att: i64) -> PersonId {
        let pid: PersonId = id(n);
        let v = json!({"id":format!("p{n}"),"name":format!("N{n}"),"alive":true,"realm_index":rlm,"location_id":loc,"attitude":att});
        self.db.upsert_person(pid, j(v));
        pid
    }
    fn loc(&mut self, p: PersonId, l: &str) {
        let mut r = ok(self.db.people.get(p).cloned());
        r.location_id = Some(l.into());
        self.db.upsert_person(p, r);
    }
    fn it(&self, i: ItemId) -> &ItemRecord {
        ok(self.db.items.get(i))
    }
    fn mf(&self, mk: &str, k: &str) -> &Value {
        ok(ok(self.db.markets.get(mk)).fields.get(k))
    }
    fn mfm(&mut self, mk: &str, k: &str) -> &mut Value {
        ok(ok(self.db.markets.get_mut(mk)).fields.get_mut(k))
    }
    fn mset(&mut self, mk: &str, k: &str, v: Value) {
        ok(self.db.markets.get_mut(mk)).fields.insert(k.into(), v);
    }
    fn buy(&mut self, pl: &str, g: &str, q: i64) -> MarketTradeOutcome {
        bulk_buy(&mut self.db, self.p1, pl, g, q, 0.0)
    }
    fn sell(&mut self, pl: &str, i: ItemId, q: i64) -> MarketTradeOutcome {
        bulk_sell(&mut self.db, self.p1, pl, &i.to_string(), q, 0.0)
    }
    fn qs(&self, pl: &str, i: ItemId) -> i64 {
        market_sell_quote(&self.db, self.p1, pl, &i.to_string(), 1).unwrap_or(-1)
    }
    fn pawn(&mut self, pl: &str, i: ItemId, y: i32) -> MarketTradeOutcome {
        pawn_item_desk_confirmed(&mut self.db, self.p1, pl, i, y, 0, true)
    }
    fn open_auc(&mut self, n: u32, sw: ItemId, res: i64) -> AuctionId {
        let aid: AuctionId = id(n);
        let v = json!({"id":format!("c{n}"),"status":"open","place_id":"l1","region_id":"r1","market_sect_id":"s1","holder_sect_id":"s1","fire_season":100,"is_great_seat":true,"sealed_screen":true,"lots":[{"lot_id":"lot_1","item_id":sw.to_string(),"consignor_id":"","v_appraised":1000,"reserve":res,"status":"pending"}]});
        self.db.auctions.insert_with_id(aid, j(v));
        assert!(auction_enter(&mut self.db, self.p1, &format!("c{n}")).ok);
        let b = json!([{"npc_id":self.p2.to_string(),"sect_id":"","cash_max":5000,"wtp_eff":1000,"passed":false}]);
        ok(ok(self.db.auctions.get_mut(aid)).live_state.as_mut())["bidders"] = b;
        aid
    }
}

#[test]
fn m11_01_arbitrage_12k_f1_guards_slippage_outbound_and_shop() {
    let _ = real_gd();
    let sh = &economy_config().shop;
    let k7: Vec<&str> = "village,town,sect_hall,minor_seat,market,city,great_seat"
        .split(',')
        .collect();
    let (da, dh) = (sh.buy_discount_asym, sh.buy_discount_half);
    let (sa, shh) = (sh.sell_bonus_asym, sh.sell_bonus_half);
    let mut rng = GodotPcg32::from_seed(2026_1201);
    let rf = |r: &mut GodotPcg32, lo: f64, hi: f64| lo + f64::from(r.randf()) * (hi - lo);
    let ch = |m: f64| gmath::clamp_f64((m - 50.0) * sh.ch_step, -sh.ch_max, sh.ch_max);
    for _ in 0..12_000 {
        let v = f64::from(1 + rng.rand_bounded(50_000));
        let base = v * rf(&mut rng, 0.5, 4.0) * rf(&mut rng, 0.5, 1.5);
        let kb = k7.get(rng.rand_bounded(8) as usize).copied().unwrap_or("");
        let ks = k7.get(rng.rand_bounded(8) as usize).copied().unwrap_or("");
        let (cb, cs) = (ch(rf(&mut rng, 0.0, 300.0)), ch(rf(&mut rng, 0.0, 300.0)));
        let st_b = rf(&mut rng, -100.0, 100.0) * f64::from(u8::from(!kb.is_empty()));
        let st_s = rf(&mut rng, -100.0, 100.0) * f64::from(u8::from(!ks.is_empty()));
        let (bp, sp) = (rf(&mut rng, -1000.0, 500.0), rf(&mut rng, -500.0, 1000.0));
        let (xb, xs) = ((-bp / 100.0).max(0.0), (sp / 100.0).max(0.0));
        let mb = [1.0 + bp / 100.0, 1.0 - da * xb / (xb + dh)][usize::from(bp < 0.0)];
        let ms = [(1.0 + sp / 100.0).max(0.5), 1.0 + sa * xs / (xs + shh)][usize::from(sp > 0.0)];
        let fb = ((1.0 - cb) * (1.0 - sh.st_buy_step * st_b) * mb).max(sh.f_buy_floor);
        let fs = ((1.0 + cs) * (1.0 + sh.st_sell_step * st_s) * ms).min(sh.f_sell_ceil);
        let mg_b = sh.mg_buy.get(kb).copied().unwrap_or(1.0);
        let mg_s = sh.mg_sell.get(ks).copied().unwrap_or(1.0);
        let pb = gmath::ceili(base * sh.bm_fin * fb * mg_b - 1e-6).max(1);
        let ps = gmath::floori(base * sh.sr_fin * fs * mg_s + 1e-6).max(1);
        let bf = gmath::ceili(base * sh.bm_fin * sh.f_buy_floor * mg_b - 1e-6).max(1);
        let sc = gmath::floori(base * sh.sr_fin * sh.f_sell_ceil * mg_b.min(mg_s) + 1e-6).max(1);
        let opt = HaggleOptions {
            min_buy_floor: bf,
            max_sell_ceil: sc,
            ..Default::default()
        };
        let hp = haggle_prices(pb, ps, true, opt);
        assert!(fb >= 0.56 - 1e-9 && fs <= 1.32 + 1e-9 && ps <= pb && (pb < 2 || ps < pb));
        assert!(hp.buy >= bf && hp.sell <= sc && hp.sell < hp.buy);
    }
    let mut w = W::new(2, 100_000.0);
    let p6 = json!({"pill6":{"kind":"pill","tier":6,"p":1.0,"s":1e9,"d":1e18,"v_ref":1000.0}});
    w.mset("mk:s1", "crafted", p6);
    let st = j(json!({"id":"s1:p1","sect":"s1","person":"p1","standing":50.0}));
    w.db.standing.insert("s1:p1".into(), st);
    let pr = w.db.people.get_mut(w.p1).unwrap();
    pr.thien_phu = Some(j(json!({"mi_luc":100.0})));
    pr.extras.insert("buy_price_pct".into(), json!(-30.0));
    pr.extras.insert("sell_price_pct".into(), json!(35.0));
    let pill = w.add(json!({"owner_id":"p1","kind":"pill","template_id":"pill_v1000","value":1000.0,"v_q0":1000.0,"qty":1.0,"extras":{"market_class":"pill6"}}));
    assert!(w.qs("l1", pill) == 792 && w.buy("l1", "pill6", 1).total_stones == 918);
    w.db.people.get_mut(w.p1).unwrap().thien_phu = Some(j(json!({"mi_luc":300.0})));
    assert_eq!(w.qs("l1", pill), 792);
    let pr = w.db.people.get_mut(w.p1).unwrap();
    pr.extras.insert("buy_price_pct".into(), json!(-500.0));
    pr.extras.insert("sell_price_pct".into(), json!(500.0));
    w.db.standing.get_mut("s1:p1").unwrap().standing = 100.0;
    for &kind in &k7 {
        w.db.places.get_mut(id(1)).unwrap().kind = Some(kind.into());
        let (sq, br) = (w.qs("l1", pill), w.buy("l1", "pill6", 1));
        assert!(br.ok && sq < br.total_stones);
    }
    let raw = w.add(json!({"owner_id":"p1","kind":"material","template_id":"tinh_thiet","value":15.0,"v_q0":15.0,"qty":1.0}));
    let raw_hi = w.qs("l1", raw);
    // T-042: Raw goods apply `actor_trade_mods` consistently while preserving strict anti-roundtrip (`sell < buy`).
    let raw_buy_hi = w.buy("l1", "tinh_thiet", 1);
    assert!(raw_buy_hi.ok && raw_hi < raw_buy_hi.total_stones);
    w.db.standing.get_mut("s1:p1").unwrap().standing = -50.0;
    w.db.people.get_mut(w.p1).unwrap().thien_phu = Some(j(json!({"mi_luc":0.0})));
    assert!(w.qs("l1", raw) < raw_hi);
    assert!(market_unit_price(&w.db, "l1", SPIRIT_STONE_ORE, true) == Some(9.0));
    assert!(market_unit_price(&w.db, "l1", SPIRIT_STONE_ORE, false) == Some(7.0));
    let ex = HaggleOptions {
        exempt: true,
        ..Default::default()
    };
    let kh = haggle_prices(9, 7, true, ex);
    assert_eq!((kh.buy, kh.sell), (9, 7));
    let mut w2 = W::new(0, 100_000.0);
    assert!(market_access_check(&w2.db, "l1", None).reason == "embargoed");
    assert!(!w2.buy("l1", "tinh_thiet", 1).ok);
    let mut p1r = w2.db.people.get(w2.p1).unwrap().clone();
    p1r.sect_id = Some("s1".into());
    w2.db.upsert_person(w2.p1, p1r);
    assert!(w2.buy("l1", "tinh_thiet", 1).ok);
    w2.db.sects.get_mut(w2.s1).unwrap().wars = Some(json!(["s2"]));
    assert!(market_access_check(&w2.db, "l1", Some("s2")).reason == "at_war");
    w2.db.sects.get_mut(w2.s1).unwrap().status = Some("fallen".into());
    assert!(market_access_check(&w2.db, "l1", Some("s1")).reason == "market_closed");
    let sr1 = w2.db.sects.get_mut(w2.s1).unwrap();
    (sr1.status, sr1.wars) = (Some("active".into()), None);
    sr1.dials = Some(json!({"openness":2,"tax":2}));
    w2.mset("mk:s1", "player", json!({}));
    let _ = w2.db.remove_item(w2.db.items_by_owner("p1")[0]);
    assert_eq!(cargo_capacity(&w2.db, w2.p1), 30);
    for (r, exp) in (1..=6).zip([150, 400, 1000, 2500, 6000, 15000]) {
        let sid = w2.add(json!({"owner_id":"p1","kind":"storage","rarity":r,"qty":1.0}));
        assert_eq!(cargo_capacity(&w2.db, w2.p1), exp);
        let _ = w2.db.remove_item(sid);
    }
    let _ = w2.add(json!({"owner_id":"p1","kind":"material","qty":1.0,"extras":{"weight":28}}));
    assert!(cargo_capacity(&w2.db, w2.p1) == 30 && cargo_weight(&w2.db, w2.p1) == 28);
    assert!(w2.buy("l1", "tinh_thiet", 3).reason == "cargo_full");
    let _ = w2.add(json!({"owner_id":"p1","kind":"storage","rarity":1,"qty":1.0}));
    w2.mfm("mk:s1", "classes")["ore1"]["pool"]["tinh_thiet"] = json!(60.0);
    assert!(w2.buy("l1", "tinh_thiet", 3).ok);
    w2.loc(w2.p1, "l2");
    assert!(w2.buy("l2", "tinh_thiet", 2).reason == "pool_exhausted");
    assert!(w2.buy("l2", "tinh_thiet", 1).ok);
    w2.loc(w2.p1, "l1");
    let mut ps = Vec::new();
    for _ in 0..4 {
        let iid = w2.add(json!({"owner_id":"p1","kind":"herb","template_id":"hoa_linh_chi","value":200.0,"v_q0":200.0,"qty":1.0,"origin_market":"mk:s1"}));
        let q = w2.qs("l1", iid);
        ps.push(q);
        assert_eq!(w2.sell("l1", iid, 1).total_stones, q);
    }
    let loc = w2.add(json!({"owner_id":"p1","kind":"herb","template_id":"hoa_linh_chi","value":100.0,"v_q0":100.0,"qty":1.0,"origin_market":"mk:s1"}));
    let imp = w2.add(json!({"owner_id":"p1","kind":"herb","template_id":"hoa_linh_chi","value":100.0,"v_q0":100.0,"qty":1.0,"origin_market":"mk:s2"}));
    let (pl, pi) = (w2.qs("l1", loc), w2.qs("l1", imp));
    assert!(ps[3] < ps[0] && pi < pl && near(pi as f64 / pl as f64, 0.88, 0.03));
    let pk = MarketKey("s1".into());
    let fl = w2.db.ledger.balance(&Holder::Pool(pk.clone())) - 5.0;
    w2.db.ledger.set_pool_reserve_floor(pk, fl);
    let pre = w2.db.ledger.balance(&Holder::Player);
    assert!(w2.sell("l1", loc, 1).reason == "pool_shortfall" && w2.db.items.get(loc).is_some());
    assert!(near(w2.db.ledger.balance(&Holder::Player), pre, 1e-9));
    let mut w3 = W::new(2, 100_000.0);
    w3.db.regions.get_mut(id(1)).unwrap().places = vec!["l2".into()];
    w3.loc(w3.p1, "l2");
    let rg = json!({"r1":{"acc":1.0,"d_r":{"ore1":200.0}}});
    w3.mset("mk:s1", "regions", rg);
    w3.mfm("mk:s1", "crafted")["pill2"]["d"] = json!(600.0);
    w3.mfm("mk:s1", "crafted")["talisman4"]["d"] = json!(2000.0);
    let tt = w3.add(json!({"owner_id":"p1","kind":"material","template_id":"tinh_thiet","value":15.0,"v_q0":15.0,"qty":5.0}));
    let hl = w3.add(json!({"owner_id":"p1","kind":"pill","template_id":"hoang_long_dan","value":90.0,"v_q0":90.0,"qty":3.0}));
    assert!(w3.sell("l2", tt, 5).total_stones == 60 && w3.sell("l2", hl, 3).total_stones == 133);
    let sa = json!({"sold_at":{"l2":{"talisman4":1000.0}}});
    w3.mset("mk:s1", "player", sa);
    let pb = w3.add(json!({"owner_id":"p1","kind":"talisman","is_phu_bao":true,"charges":2.0,"max_charges":3.0,"v_q0":6300.0,"qty":1.0}));
    assert_eq!(v_appraised(w3.it(pb)), 4200);
    assert!(pawn_item_desk(&mut w3.db, w3.p1, "l2", pb, 1200, 0).total_stones == 1897);
    assert!(w3.mf("mk:s1", "player")["sold_at"]["l2"]["talisman4"].as_f64() == Some(1000.0));
    let eq_id = w3.art("p1", 1, 1, 100.0, false);
    w3.db.people.get_mut(w3.p1).unwrap().equipped = Some(json!([eq_id.to_string()]));
    for (iid, e) in [
        (w3.add(json!({"owner_id":"p1","kind":"artifact","tier":1,"grade":1,"value":100.0,"qty":1.0,"bound":true})), "bound_item"),
        (w3.add(json!({"owner_id":"p1","kind":"artifact","tier":1,"grade":1,"value":100.0,"qty":1.0,"reserved":true})), "reserved_item"),
        (w3.add(json!({"owner_id":"p1","kind":"artifact","tier":1,"grade":1,"value":100.0,"qty":1.0,"consigned":true})), "consigned_item"),
        (w3.add(json!({"owner_id":"p1","kind":"talisman","is_phu_bao":true,"charges":0.0,"max_charges":3.0,"v_q0":1000.0,"qty":1.0})), "spent_phu_bao"),
        (w3.add(json!({"owner_id":"p1","kind":"herb","template_id":"ngung_khi_thao","value":10.0,"qty":1.0,"plot":0})), "planted_herb"),
        (eq_id, "equipped_item"),
        (w3.add(json!({"owner_id":"p1","kind":"cong_phap","tier":2,"value":1000.0,"v_q0":1000.0,"qty":1.0,"extras":{"sect_owner_id":"s1"}})), "forbidden_sect_manual"),
    ] {
        assert!(validate_outbound_item(&w3.db, w3.p1, "l2", iid, true).unwrap_err() == e);
    }
    let nat = w3.art("p1", 2, 3, 0.0, true);
    w3.db.people.get_mut(w3.p1).unwrap().natal_item_id = Some(nat.to_string());
    assert!(w3.pawn("l2", nat, 1200).ok);
    assert!(w3.db.people.get(w3.p1).unwrap().natal_item_id.is_none());
    [&w, &w2, &w3].into_iter().for_each(|x| x.chk("01"));
}

#[test]
fn m11_02_pavilion_cap_showcase_50_seeds_vault_and_stock_bans() {
    let mut w = W::new(2, 40_000.0);
    snapshot_pool_starts(&mut w.db);
    assert!(w.mf("mk:s1", "pool_start_of_season").as_f64() == Some(40_000.0));
    let sw = w.art("p1", 3, 4, 0.0, true);
    let uc = pawn_item_desk(&mut w.db, w.p1, "l1", sw, 1200, 0);
    assert_eq!(v_appraised(w.it(sw)), 46_400);
    assert!(!uc.ok && uc.reason == "pool_shortfall" && uc.total_stones == 10_000);
    assert_eq!(w.pawn("l1", sw, 1200).total_stones, 10_000);
    assert!(w.it(sw).owner_id.as_deref() == Some("showcase:l1"));
    let pl = w.mf("mk:s1", "player");
    assert!(pl["pawn_paid_season"].as_f64() == Some(10_000.0) && pl.get("sell").is_none());
    let r3 = w.add(json!({"owner_id":"p1","kind":"storage","rarity":3,"qty":1.0}));
    let pb = w.add(json!({"owner_id":"p1","kind":"talisman","is_phu_bao":true,"charges":2.0,"max_charges":3.0,"v_q0":3000.0,"qty":1.0}));
    assert!(w.pawn("l1", r3, 1200).reason == "pawn_cap_exhausted" && w.pawn("l1", pb, 1200).ok);
    assert!(w.mf("mk:s1", "player")["pawn_paid_season"].as_f64() == Some(10_000.0));
    let cfg = economy_config().clone();
    let _ = s7_economy(&mut w.db, &cfg, None);
    let _ = try_s7a_money(&mut w.db, &cfg, 1200, 1, None).expect("try_s7a_money");
    let pbal = |x: &W| x.db.ledger.balance(&Holder::Pool(MarketKey("s1".into())));
    let ps = fv(w.mf("mk:s1", "pool_start_of_season"));
    assert!(w.mf("mk:s1", "player").get("pawn_paid_season").is_none() && near(ps, pbal(&w), 1e-6));
    let mut w2 = W::new(2, 200_000.0);
    let sw3 = w2.art("p1", 3, 4, 0.0, true);
    assert!(w2.pawn("l1", sw3, 1200).ok && showcase_buy_price(w2.it(sw3)) == 83_520);
    let p0 = pbal(&w2);
    assert!(buy_showcase(&mut w2.db, w2.p1, "l1", sw3).total_stones == 83_520);
    assert!(near(pbal(&w2), p0 + 83_520.0, 1e-6));
    assert!(w2.it(sw3).origin_market.as_deref() == Some("mk:s1"));
    assert!(w2.mf("mk:s1", "turnover_player").as_f64() == Some(83_520.0));
    let cp = w2.add(json!({"owner_id":showcase_owner("l1"),"kind":"cong_phap","tier":2,"value":1500.0,"v_q0":1500.0,"qty":1.0}));
    assert!(buy_showcase(&mut w2.db, w2.p1, "l1", cp).ok && w2.it(cp).market_bought == Some(true));
    let ml = w2.add(json!({"owner_id":"p1","kind":"cong_phap","tier":2,"value":2000.0,"v_q0":2000.0,"qty":1.0,"extras":{"sect_owner_id":"s2"}}));
    let ms = w2.add(json!({"owner_id":"p1","kind":"cong_phap","tier":2,"value":2000.0,"v_q0":2000.0,"qty":1.0,"extras":{"sect_owner_id":"s2","shelf_origin":true}}));
    assert_eq!(w2.pawn("l1", ml, 1200).total_stones, 1650);
    assert_eq!(w2.pawn("l1", ms, 1200).total_stones, 1100);
    assert!(is_destroyed(w2.it(ml)) && is_destroyed(w2.it(ms)));
    let disc: usize = (4800..4820)
        .map(|s| tick_manual_leaks(&mut w2.db, s, "m11"))
        .sum();
    assert!(disc >= 1 && w2.db.standing.get("s2:p1").unwrap().standing <= -40.0 + 1e-6);
    let ttd = w2.add(json!({"owner_id":"p1","kind":"pill","template_id":"tay_tuy_dan","value":2000.0,"v_q0":2000.0,"qty":3.0,"extras":{"max_uses":3}}));
    assert!(w2.pawn("l1", ttd, 1200).ok && w2.it(ttd).qty == Some(2.0));
    w2.mset("mk:s1", "pool_start_of_season", json!(0.5));
    assert!(w2.pawn("l1", ttd, 1200).reason == "pawn_cap_exhausted");
    let (sh1, sh2) = (showcase_owner("l1"), showcase_owner("l2"));
    let mut wc = W::new(2, 200_000.0);
    let (mut c_tot, mut g_tot, mut kinds) = (0usize, 0usize, BTreeSet::new());
    for s in 1..=50 {
        let _ = curate_showcase_yearly(&mut wc.db, 1200 + s, &format!("s_{s}"));
        let ci = wc.db.items_by_owner(&sh2).to_vec();
        let gi = wc.db.items_by_owner(&sh1).to_vec();
        assert!(ci.len() <= 2 && !gi.is_empty() && gi.len() <= 4);
        (c_tot, g_tot) = (c_tot + ci.len(), g_tot + gi.len());
        for iid in ci.into_iter().chain(gi) {
            let x = wc.it(iid);
            kinds.insert(x.kind.clone().unwrap_or_default());
            assert!(is_non_fungible(x) && !is_t2_low_grade_junk(x) && x.unique != Some(true));
            assert!(!is_permanent_max_uses_pill(x) && x.named.as_deref().unwrap_or("").is_empty());
            assert!(x.kind.as_deref() != Some("artifact") || x.grade.unwrap_or(0) < 3);
        }
    }
    assert!(c_tot > 0 && g_tot > c_tot && kinds.len() >= 5);
    let mut wv = W::new(2, 200_000.0);
    wv.loc(wv.p1, "l3");
    let vil = wv.add(json!({"owner_id":"p1","kind":"storage","rarity":3,"qty":1.0}));
    assert!(wv.pawn("l3", vil, 1210).ok && wv.it(vil).owner_id.as_deref() == Some("vault:l1"));
    wv.loc(wv.p1, "l2");
    let mut ids = Vec::new();
    for i in 0..4 {
        let iid = wv.add(json!({"owner_id":"p1","kind":"storage","rarity":3 + (i % 2),"qty":1.0}));
        assert!(wv.pawn("l2", iid, 1210).ok);
        ids.push(iid);
    }
    assert_eq!(wv.db.items_by_owner(&sh2).len(), 2);
    assert_eq!(wv.db.items_by_owner(&vault_owner("l2")).len(), 2);
    let vsq = |i| wv.it(i).extras.get("vault_seq").and_then(Value::as_i64);
    assert_eq!((vsq(ids[2]), vsq(ids[3])), (Some(1), Some(2)));
    let jnk = wv.art("p1", 2, 1, 300.0, false);
    assert!(wv.pawn("l2", jnk, 1210).ok && is_destroyed(wv.it(jnk)));
    assert!(wv.it(jnk).owner_id.is_none());
    assert_eq!(curate_showcase_yearly(&mut wv.db, 1211, "exp"), 0);
    assert_eq!(curate_showcase_yearly(&mut wv.db, 1212, "exp"), 5);
    let dead = |i| is_destroyed(wv.it(i)) && wv.it(i).owner_id.is_none();
    assert!(ids.into_iter().chain([vil]).all(dead));
    let cat = goods_catalogue().unwrap();
    let mut w5 = W::new(2, 100_000.0);
    for h in "anh_tam_lien,hoa_than_qua,hoang_tinh_sam,kim_tuy_qua".split(',') {
        assert!(cat.is_breakthrough_main_herb(h) && w5.buy("l1", h, 1).reason == "not_for_sale");
    }
    assert!(!cat.is_breakthrough_main_herb("hoa_linh_chi") && w5.buy("l1", "hoa_linh_chi", 1).ok);
    for p in "dien_tho_dan,tay_tuy_dan,truc_co_dan,hoa_than_dan".split(',') {
        assert!(cat.is_permanent_or_breakthrough_pill(p) && cat.good(p).is_none());
        assert!(w5.buy("l1", p, 1).reason == "not_for_sale");
    }
    let n0 = w5.db.items_by_owner("p1").len();
    assert!(w5.buy("l1", "hoa_linh_chi", 2).ok && w5.db.items_by_owner("p1").len() == n0);
    assert!(w5.it(w5.db.items_by_owner("p1")[0]).qty == Some(3.0));
    let par = w5.add(json!({"owner_id":"p2","kind":"cong_phap","tier":2,"value":1500.0,"v_q0":1500.0,"qty":1.0,"shelf_protected":true,"lost":true,"lost_since":0}));
    let er = validate_outbound_item(&w5.db, w5.p2, "l1", par, true).unwrap_err();
    assert_eq!(er, "npc_trade_banned");
    let plain: ItemRecord = j(json!({"kind":"cong_phap","tier":2,"value":1500.0}));
    assert!(!items_stack_compatible(w5.it(par), &plain));
    assert!(decay_lost_items(&mut w5.db, 500).is_empty() && w5.db.items.get(par).is_some());
    assert!(gc_mundane_dead_and_unowned_items(&mut w5.db, 500, 30) == 0);
    assert!(compact_living_npc_item_clutter(&mut w5.db, Some(w5.p1), 0, 0, None, 1) == 0);
    for y in 0..20 {
        let _ = curate_showcase_yearly(&mut w5.db, 1300 + y, "ac91");
        let s = 5200 + i64::from(y) * 4;
        let _ = create_announced_auction(&mut w5.db, "l1", s, s + 4, 4, 91 + y as u64);
    }
    let ok_i = |(_, x): (_, &ItemRecord)| {
        x.unique != Some(true) && x.named.as_deref().unwrap_or("").is_empty()
    };
    assert!(w5.db.items.iter().all(ok_i));
    [&w, &w2, &wc, &wv, &w5]
        .into_iter()
        .for_each(|x| x.chk("02"));
}

#[test]
fn m11_03_economy_formulas_a_to_l2_trade_goods_and_craft_economy() {
    let gd = real_gd();
    let cfg = economy_config().clone();
    assert!(near(trade_mult(&cfg, 6), 1.9, 1e-9));
    let reach = gmath::exp(-150.0 / (cfg.access.d_reach * trade_mult(&cfg, 6)));
    let dr = gmath::pow(cfg.access.road_danger, 6.0);
    let safe = 1.0 - cfg.access.lambda_road * dr * (1.0 - reach);
    assert!(near(reach, 0.7292, 2e-4) && near(safe, 0.9836, 2e-4));
    assert!(near(reach * safe, 0.7172, 2e-4));
    let mut w = W::new(2, 100_000.0);
    let lv = |h, t| Some(json!({"holdings":h,"institutions":4,"military":6,"trade":t}));
    w.db.sects.get_mut(w.s1).unwrap().levels = lv(6, 6);
    w.db.sects.get_mut(w.s2).unwrap().levels = lv(4, 4);
    w.db.regions.get_mut(id(1)).unwrap().production_value = Some(json!({"ngung_khi_thao":12e3}));
    w.db.regions.get_mut(id(2)).unwrap().production_value = Some(json!({"ngung_khi_thao":200.0}));
    let c1 = json!({"herb1":{"kind":"herb","p":0.90,"s":6000.0,"d":2000.0,"d_min":50.0,"bs":1.0,"d_scale":1.0,"cover":1.5,"pool":{"ngung_khi_thao":6000.0}},"ore1":{"kind":"ore","p":1.0,"s":0.0,"d":1000.0,"d_min":50.0,"bs":1.0,"d_scale":1.0,"cover":0.1}});
    let c2 = json!({"herb1":{"kind":"herb","p":1.35,"s":100.0,"d":3000.0,"d_min":50.0,"bs":1.0,"d_scale":1.0,"cover":0.5,"pool":{"ngung_khi_thao":100.0}},"ore1":{"kind":"ore","p":1.0,"s":5000.0,"d":500.0,"d_min":50.0,"bs":1.0,"d_scale":1.0,"cover":2.0}});
    w.mset("mk:s1", "classes", c1);
    w.mset("mk:s2", "classes", c2);
    let v1 = json!({"id":"v1","region_id":"r1","neighbours":[{"province":"v2","border":10}]});
    let v2 = json!({"id":"v2","region_id":"r2","neighbours":[{"province":"v1","border":10}]});
    w.db.provinces.insert_with_id(id(1), j(v1));
    w.db.provinces.insert_with_id(id(2), j(v2));
    w.db.regions.get_mut(id(1)).unwrap().price_index = Some(json!({"herb1":1.065}));
    let up = |p| market_unit_price(&w.db, p, "ngung_khi_thao", true).unwrap();
    assert!(near(up("l3") / up("l2"), 1.15, 1e-6));
    assert!(s7_economy(&mut w.db, &cfg, None).link_flows >= 1);
    let h1 = &w.mf("mk:s1", "classes")["herb1"];
    let h2 = &w.mf("mk:s2", "classes")["herb1"];
    assert!(near(fv(&h1["supply_last"]), 0.815_384_6 * 12_000.0, 1.0));
    assert!(fv(&h1["exp"]) > 0.0 && near(fv(&h1["exp"]), fv(&h2["imp"]), 1e-6));
    assert!(fv(&w.mf("mk:s1", "classes")["ore1"]["p"]) <= 1.10 + 1e-9);
    assert!(near(local_price(&w.db, "r1", "herb1"), fv(&h1["p"]), 1e-5));
    w.mfm("mk:s1", "regions")["r1"]["acc"] = json!(0.5);
    record_region_player_trade(&mut w.db, "r1", "herb1", 5000.0, 0.0, 0.0);
    let _ = s7_economy(&mut w.db, &cfg, None);
    assert!(local_price(&w.db, "r1", "herb1") > 0.0);
    assert!(
        try_s7a_money(&mut w.db, &cfg, 1200, 1, None)
            .expect("try_s7a_money")
            .stage_trace
            .len()
            == 7
    );
    let p2r = w.db.people.get(w.p2).unwrap();
    assert!(p2r.prov.unwrap_or(0.0) <= cfg.provision.prov_max + 1e-9);
    assert!(p2r.stone_boost.unwrap_or(0.0) <= cfg.money.absorb_cap + 1e-9);
    w.chk("03a");
    assert_eq!([1, 2, 3, 4, 5, 6].map(band_of), [1, 1, 2, 2, 3, 3]);
    let cat = goods_catalogue().unwrap();
    assert!(cat.good("anh_tam_lien").unwrap().class_id == "herb3");
    assert!(cat.good("tinh_thiet").unwrap().class_id == "ore1");
    let mut wt = W::new(2, 50_000.0);
    let hb1 = json!({"kind":"herb","p":1.0,"s":10000.0,"pool":{"bang_tam_thao":1500.0,"xich_huyet_dang":8500.0}});
    let hb2 = json!({"kind":"herb","p":1.0,"s":27500.0,"pool":{"xich_huyet_dang":27500.0}});
    wt.mfm("mk:s1", "classes")["herb2"] = hb1;
    wt.mfm("mk:s2", "classes")["herb2"] = hb2;
    let ok_s = |m, g, e| near(scarcity_factor(&wt.db, m, g), e, 2e-3);
    assert!(ok_s("mk:s1", "bang_tam_thao", 0.811) && ok_s("mk:s1", "xich_huyet_dang", 1.033));
    assert!(ok_s("mk:s2", "bang_tam_thao", 1.505) && ok_s("mk:s2", "xich_huyet_dang", 1.000));
    let mut cfg_nl = cfg.clone();
    cfg_nl.links.enabled = false;
    let sub_u = (cat.good("anh_tam_lien").unwrap().unit_value * 0.4).floor();
    let h3 = json!({"herb3":{"kind":"herb","p":1.0,"s":2000.0 + sub_u,"d":1500.0,"d_min":50.0,"bs":1.0,"d_scale":1.0,"pool":{"ngung_khi_thao":2000.0,"anh_tam_lien":sub_u}}});
    wt.mset("mk:s1", "classes", h3);
    let _ = s7_economy(&mut wt.db, &cfg_nl, None);
    let atl = fv(&wt.mf("mk:s1", "classes")["herb3"]["pool"]["anh_tam_lien"]);
    assert!(near(atl, sub_u, 1e-6));
    let alch = alchemy_config_from_gd(gd);
    let ff = |k| fuel_frac_for_recipe(&alch, &recipe_from_gd(gd, k).unwrap());
    let rf = |k| recipe_fuel_gd(gd, k, 1.0);
    assert!(near(ff("tu_khi_dan"), 0.05, 1e-9) && near(ff("ngoc_tuy_dan"), 0.10, 1e-9));
    assert!(near(ff("thai_thanh_hoa_dan"), 0.20, 1e-9));
    assert!(near(craft_fuel_rates().talisman_ink_frac, 0.44, 1e-9));
    assert!(rf("thai_thanh_hoa_dan") == Some(4400) && rf("hoa_than_dan") == Some(0));
    let mut pk: ItemRecord = j(json!({"kind":"pill","template_id":"tu_khi_dan","value":12.0}));
    assert!(item_class_key(&pk) == "pill1");
    pk.template_id = Some("hoa_than_dan".into());
    assert!(item_class_key(&pk).is_empty());
    let mut wc = W::new(2, 100_000.0);
    wc.mset("mk:s1", "classes", json!({}));
    wc.mset("mk:s1", "crafted", json!({"pill5":{"kind":"pill","tier":5,"p":2.5,"s":0.0,"d_min":60.0,"plan":0.0,"plan_ref":100.0,"cover":0.0,"fill_now":1.0}}));
    let mut prev = 2.5;
    for _ in 0..12 {
        let _ = s7_economy(&mut wc.db, &cfg_nl, None);
        let cur = fv(&wc.mf("mk:s1", "crafted")["pill5"]["p"]);
        assert!(cur < prev && cur >= 1.0 - 1e-6);
        prev = cur;
    }
    assert!(prev < 1.3);
    wc.mset("mk:s1", "classes", json!({"herb1":{"kind":"herb","p":1.0,"s":50_000.0,"bs":1.0,"d_scale":1.0,"pool":{"ngung_khi_thao":50_000.0}},"herb3":{"kind":"herb","p":1.0,"s":0.0,"bs":0.0,"d_scale":1.0,"pool":{}}}));
    wc.mset("mk:s1", "crafted", json!({"pill5":{"kind":"pill","tier":5,"p":2.2,"s":0.0,"d_min":60.0,"plan":1000.0,"plan_ref":1000.0,"cover":0.0}}));
    let _ = s7_economy(&mut wc.db, &cfg_nl, None);
    let p5 = &wc.mf("mk:s1", "crafted")["pill5"];
    assert!(fv(&p5["out"]) > 500.0 && fv(&p5["fill"]) > 0.5);
    let mut ws = W::new(2, 100_000.0);
    let _ = ws.npc(30, 4, "l1", 0);
    ws.mset("mk:s1", "classes", json!({}));
    ws.mset("mk:s1", "crafted", json!({"pill5":{"kind":"pill","tier":5,"p":2.5,"s":0.0,"d":500.0,"d_min":50.0,"plan":0.0,"out":0.0,"cover":0.0}}));
    (0..4).for_each(|_| {
        let _ = s7_economy(&mut ws.db, &cfg_nl, None);
    });
    let is_s = |x: &(_, &EventRecord)| x.1.event_type.as_deref() == Some("shortage");
    assert_eq!(ws.db.events.iter().filter(is_s).count(), 1);
    let _ = s7_economy(&mut ws.db, &cfg_nl, None);
    assert_eq!(ws.db.events.iter().filter(is_s).count(), 1);
    let hot = json!({"pill":2.2,"pill1":2.2,"pill2":2.2,"pill3":2.2,"herb":2.0,"herb1":2.0,"herb2":2.0,"ore":2.0,"ore1":2.0,"ore2":2.0});
    wc.db.regions.get_mut(id(1)).unwrap().price_index = Some(hot);
    wc.db.sects.get_mut(wc.s1).unwrap().lineage_elements = vec!["kim".into(), "moc".into()];
    let stock = treasury_stock_for(wc.db.sects.get(wc.s1).unwrap(), 12, gd, &wc.db);
    assert!(stock.len() >= 3);
    let (sr, sf_c) = (cfg.shop.sr_raw, cfg.shop.sr_fin * cfg.shop.f_sell_ceil);
    for e in &stock {
        let u = e.market_value / f64::from(e.qty.max(1));
        let k = [sf_c, sr][usize::from(e.kind == "herb" || e.kind == "material")];
        let fl = (gmath::floori(u * e.p_loc * k + 1e-6).max(1) * i64::from(e.qty)) as f64;
        assert!(e.p_loc >= 2.0 - 1e-6 && e.cost_lt + 1e-6 >= fl);
    }
    wc.chk("03b");
}

#[test]
fn m11_04_auctions_feud_spite_proxy_and_barter_two_stage_appraisal() {
    let _ = real_gd();
    let cfg = economy_config();
    let vs = &cfg.grand_auctions.venues;
    assert!(near(cfg.auction.house_reserve_mult, 0.90, 1e-9) && house_reserve_of(1000) == 900);
    assert!(vs.len() == 10 && vs.iter().all(|v| !v.specialty_categories.is_empty()));
    let mut w = W::new(2, 100_000.0);
    let pl1 = w.db.places.get_mut(id(1)).unwrap();
    (pl1.continent_id, pl1.name) = (Some(50), "Vật Hoa Thị".into());
    let _ = w.add(json!({"owner_id":vault_owner("l1"),"kind":"storage","rarity":3,"value":1000.0,"v_q0":1000.0,"qty":1.0,"extras":{"vault_seq":1,"auction_unsold_count":1}}));
    let aid_s = create_announced_auction(&mut w.db, "l1", 96, 100, 4, 424_242).unwrap();
    let aid: AuctionId = parse_prefixed_id("c", &aid_s).unwrap();
    let auc = w.db.auctions.get(aid).unwrap();
    let lot0 = &auc.lots[0];
    assert!(auc.sealed_screen && auc.grand_venue_id == 50);
    assert!(lot0["returning_unsold"] == json!(true) && lot0["reserve"] == json!(800));
    let tv = json!({"id":"p1|p2","a":"p1","b":"p2","feud":{"p2":{"since":10,"reason":"kin"}}});
    w.db.upsert_tie(id(1), j(tv));
    let sw = w.art("auction:c99", 2, 3, 0.0, true);
    let a2 = w.open_auc(99, sw, 900);
    assert_eq!(compute_jump_bid(0, 900, "", 0.30), 1170);
    let jr = auction_jump_bid(&mut w.db, w.p1, "c99", 0.30, 100);
    assert!(jr.ok && !jr.lot_settled && jr.leader_id == "p2");
    assert!(jr.current_bid > 1170 && jr.current_bid <= 1450);
    let ls = w.db.auctions.get(a2).unwrap().live_state.as_ref().unwrap();
    assert!(ls["log"].as_array().unwrap().last().unwrap()["spite_bid"].as_bool() == Some(true));
    let plo = auction_proxy_bid(&mut w.db, w.p1, "c99", 1300, 100);
    let phi = auction_proxy_bid(&mut w.db, w.p1, "c99", 1600, 100);
    assert!(plo.ok && !plo.lot_settled && plo.leader_id == "p2");
    assert!(phi.ok && phi.lot_settled && phi.leader_id == "p1" && phi.current_bid <= 1600);
    let sw2 = w.art("auction:c100", 2, 3, 0.0, true);
    let _ = w.open_auc(100, sw2, 900);
    let b14 = auction_bid(&mut w.db, w.p1, "c100", 1420, 100);
    assert!(b14.ok && !b14.lot_settled && b14.leader_id == "p2" && b14.current_bid == 1450);
    w.chk("04a");
    let app = &cfg.appraisal;
    let auc_net = app.auction_bid_cap * (1.0 - cfg.auction.house_fee);
    assert!(app.pawn_rate < app.barter_bid_cap && app.barter_bid_cap < auc_net);
    assert!(auc_net < app.ask_mult && app.ask_mult < app.showcase_markup);
    let mut wb = W::new(2, 100_000.0);
    wb.db.people.get_mut(wb.p2).unwrap().npc_traits = Some(j(json!({"personality":["collector"]})));
    let (sw_u_id, sw_h_id) = (wb.art("p1", 2, 4, 0.0, true), wb.art("p1", 4, 4, 0.0, true));
    let (sw_u, sw_h) = (wb.it(sw_u_id).clone(), wb.it(sw_h_id).clone());
    assert!(npc_surplus_ask(&sw_u) == gmath::ceili(1.25 * v_appraised(&sw_u) as f64 - 1e-6));
    let nr = wb.db.people.get(wb.p2).unwrap();
    let (gu, fu) = evaluate_npc_item_fit(&wb.db, nr, &sw_u);
    let (gh, fh) = evaluate_npc_item_fit(&wb.db, nr, &sw_h);
    assert!(gu > 0.0 && fu >= 0.0 && gh == 0.0 && fh < 0.0);
    let wu = compute_npc_wtp(&wb.db, nr, &sw_u, 4800, false, false, None);
    let wf = compute_npc_wtp(&wb.db, nr, &sw_h, 4800, false, false, None);
    assert!(wu.is_upgrade && wu.wtp_mult > 0.80 && wu.wtp_mult <= 1.15 + 1e-9);
    assert!(!wf.is_upgrade && near(wf.fodder_mult, 0.80, 1e-9) && near(wf.wtp_mult, 0.80, 1e-9));
    let wtp = |x: &ItemRecord, s, a| compute_npc_wtp(&wb.db, nr, x, s, a, a, None).wtp_mult;
    let tv = json!({"kind":"pill","template_id":"tay_tuy_dan","tier":1,"value":2000.0,"extras":{"max_uses":3}});
    let mut ttd: ItemRecord = j(tv);
    assert!(near(wtp(&ttd, 4800, false), 0.79, 1e-9) && wtp(&ttd, 4800, true) > 0.79);
    ttd.tier = Some(4);
    assert!(near(wtp(&ttd, 4800, false), 0.79, 1e-9));
    let mut bp: ItemRecord = j(json!({"kind":"artifact_blueprint","grade":2,"value":1000.0}));
    assert!(wtp(&bp, 4800, false) > 0.80);
    bp.extras.insert("shelf_origin".into(), json!(true));
    let cv = json!({"kind":"cong_phap","tier":2,"value":1500.0,"market_bought":true});
    let cp_mb: ItemRecord = j(cv);
    assert!(near(wtp(&bp, 4800, false), 0.55, 1e-9) && near(wtp(&cp_mb, 4800, false), 0.55, 1e-9));
    let mut sw_a = sw_u;
    sw_a.auction_bought_s = Some(4798);
    assert!(near(wtp(&sw_a, 4800, false), 0.80, 1e-9) && wtp(&sw_a, 4802, false) > 0.80);
    let (p_n, p_z) = (wb.npc(10, 2, "l1", 5), wb.npc(11, 2, "l1", 15));
    let z_eq = wb.art("p11", 2, 2, 800.0, false);
    let z_cp = wb.add(json!({"owner_id":"p11","kind":"cong_phap","tier":2,"value":1000.0,"v_q0":1000.0,"qty":1.0,"origin_market":"mk:orig_z"}));
    let z_uq = wb.art("p11", 2, 4, 0.0, true);
    wb.db.people.get_mut(p_z).unwrap().equipped = Some(json!([z_eq.to_string()]));
    let cz = npc_barter_items(&wb.db, p_z);
    let has = |i, l| cz.iter().any(|e| e.item_id == i && e.locked == l);
    assert!(cz.iter().all(|e| e.item_id != z_eq) && has(z_cp, false) && has(z_uq, true));
    let ab = |p, o: &[ItemId]| appraise_barter(&wb.db, wb.p1, p, &[sw_u_id], o);
    assert!(ab(p_n, &[]).reason == "attitude_too_low");
    assert!(ab(p_z, &[z_uq]).reason == "attitude_too_low_unique");
    let apz = ab(p_z, &[z_cp]);
    assert!(apz.ok && apz.npc_boot_max == 0 && apz.v_npc_received >= 1);
    assert!(barter_commit(&mut wb.db, wb.p1, p_z, &[sw_u_id], &[z_cp], 0, 0).ok);
    assert!(wb.it(z_cp).market_bought == Some(true));
    assert!(wb.it(z_cp).origin_market.as_deref() == Some("mk:orig_z"));
    let sw3 = wb.art("p1", 2, 4, 0.0, true);
    let cap = appraise_barter(&wb.db, wb.p1, wb.p2, &[sw3], &[]).npc_boot_max;
    let ov = barter_commit(&mut wb.db, wb.p1, wb.p2, &[sw3], &[], 0, cap + 1);
    assert!(ov.reason == "npc_boot_exceeds_cap");
    assert!(barter_commit(&mut wb.db, wb.p1, wb.p2, &[sw3], &[], 0, cap).ok);
    let st3 = wb.add(json!({"owner_id":"p1","kind":"pill","template_id":"tay_tuy_dan","tier":1,"value":1000.0,"v_q0":1000.0,"qty":3.0,"extras":{"max_uses":3}}));
    let spo = barter_commit(&mut wb.db, wb.p1, wb.p2, &[st3], &[], 0, 0);
    assert!(spo.ok && wb.it(st3).qty == Some(2.0) && spo.transferred_to_npc[0] != st3);
    let fcp = wb.add(json!({"owner_id":"p1","kind":"cong_phap","tier":2,"value":1500.0,"v_q0":1500.0,"qty":1.0,"extras":{"sect_owner_id":"s2"}}));
    assert!(barter_commit(&mut wb.db, wb.p1, wb.p2, &[fcp], &[], 0, 0).ok);
    let ml = wb.db.world.extras.get("w_manual_leaks").unwrap();
    let lk = ml.get("leaks").unwrap().as_array().unwrap();
    let is_b = |l: &Value| l["channel"] == "barter" && l["holder_id"] == "p2";
    assert!(lk.iter().any(is_b));
    wb.chk("04b");
}

#[test]
fn m11_05_lost_30yr_decay_death_drops_and_named_placement_ac_id_90() {
    let gd = real_gd();
    assert!(item_rarity_of(&j(json!({"kind":"pill","template_id":"truc_co_dan"}))) == 4);
    assert!(item_rarity_of(&j(json!({"kind":"artifact","grade":4}))) == 5);
    assert!(item_rarity_of(&j(json!({"kind":"artifact","grade":0}))) == 1);
    assert!(item_rarity_of(&j(json!({"kind":"cong_phap","tier":3}))) == 5);
    let wait = item_rarity_config().lost_decay_years as i32;
    assert_eq!(wait, 30);
    let mut w = W::new(2, 50_000.0);
    let ord = w.add(json!({"owner_id":"l1","kind":"artifact","tier":1,"grade":1,"value":100.0,"qty":1.0,"lost":true,"lost_since":0}));
    let pkd = w.add(json!({"owner_id":"p2","kind":"artifact","tier":1,"grade":1,"qty":1.0}));
    let knm = w.add(json!({"owner_id":"l1","kind":"artifact","tier":1,"grade":1,"value":100.0,"qty":1.0,"lost":true,"lost_since":0,"named":"x"}));
    let kbd = w.add(json!({"owner_id":"l1","kind":"artifact","tier":1,"grade":1,"value":100.0,"qty":1.0,"lost":true,"lost_since":0,"bound":true}));
    let krs = w.add(json!({"owner_id":"l1","kind":"artifact","tier":1,"grade":1,"value":100.0,"qty":1.0,"lost":true,"lost_since":0,"reserved":true}));
    let krr = w.add(json!({"owner_id":"l1","kind":"artifact","tier":1,"grade":3,"value":100.0,"qty":1.0,"lost":true,"lost_since":0}));
    let uns = w.add(json!({"owner_id":"l1","kind":"artifact","tier":1,"grade":1,"value":100.0,"qty":1.0,"lost":true}));
    assert!(decay_lost_items(&mut w.db, wait - 1).is_empty());
    assert!(w.it(uns).lost_since == Some(i64::from(wait - 1)));
    assert!(decay_lost_items(&mut w.db, wait).len() == 1 && w.db.items.get(ord).is_none());
    let has = |i| w.db.items.get(i).is_some();
    assert!([pkd, knm, kbd, krs, krr].into_iter().all(has));
    assert!(decay_lost_items(&mut w.db, wait * 2 - 2).is_empty());
    assert!(decay_lost_items(&mut w.db, wait * 2 - 1).len() == 1 && w.db.items.get(uns).is_none());
    let (pv, pk) = (w.npc(20, 2, "l1", 0), w.npc(21, 2, "l1", 0));
    w.db.people.get_mut(pv).unwrap().cast_key = Some("cast_v".into());
    let free = w.art("p20", 2, 3, 0.0, true);
    let bnd = w.add(json!({"owner_id":"p20","kind":"artifact","base":"phi_kiem","element":"kim","tier":2,"grade":3,"qty":1.0,"unique":true,"named":"u2","bound":true}));
    w.db.people.get_mut(pv).unwrap().equipped = Some(json!([free.to_string()]));
    let mut rq = DeathRequest {
        person_id: pv,
        year: 1205,
        season: 0,
        cause: "d",
        cause_key: "duel",
        killer: Some(pk),
        heir: None,
        next_player_id: None,
    };
    let _ = npc_death(&mut w.db, &rq).unwrap();
    assert!(w.it(free).owner_id.as_deref() == Some("p21"));
    assert!(w.it(bnd).owner_id.as_deref() == Some("l1") && w.it(bnd).lost == Some(true));
    assert!(w.db.people.get(pv).unwrap().equipped.is_none());
    let nk = w.art("p2", 2, 3, 0.0, true);
    (rq.person_id, rq.year, rq.killer) = (w.p2, 1206, None);
    let _ = npc_death(&mut w.db, &rq).unwrap();
    assert!(w.it(nk).owner_id.as_deref() == Some("l1") && w.it(nk).lost == Some(true));
    let (nm, cat) = (&gd.items_artifacts.named, goods_catalogue().unwrap());
    let ni = |k| nm.get(k).and_then(DataVal::as_i64);
    assert!(ni("unique_return_years") == Some(50) && ni("holder_realm_min") == Some(2));
    assert!(
        gd.named_items
            .iter()
            .filter(|t| cat.is_named_unique(&t.2.id))
            .count()
            > 50
    );
    let fix = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let (mut bytes, mut f) = (Vec::new(), std::fs::File::open(fix).unwrap());
    f.read_to_end(&mut bytes).unwrap();
    let wdb = import_godot_json_save(&bytes).unwrap().db;
    let mut seen = BTreeSet::new();
    for &iid in wdb.items_by_named() {
        let x = wdb.items.get(iid).unwrap();
        let (nid, o) = (
            x.named.as_deref().unwrap_or(""),
            x.owner_id.as_deref().unwrap_or(""),
        );
        if cat.is_named_unique(nid) {
            assert!(seen.insert(nid.to_owned()) && (o.starts_with(['p', 'l']) || o.contains(':')));
        }
    }
    assert!(!seen.is_empty());
}
