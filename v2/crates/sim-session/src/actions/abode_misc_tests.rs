//! Unit tests for `abode_*`, `beasts_*`, and `world_misc*` (`RC5A-P0-09`, `P0-13`, `P1-03`,
//! `P1-06`+`IC-15`, `P1-07`, `P1-08`, `P1-09`, `P1-10`, `P1-17`, `P1-20`, `P2-01..P2-11`, `P3-02`).

use std::collections::BTreeMap;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::records_entities::ThienPhuRecord;
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, ItemRecord, MarketRecord, PersonRecord,
    PlaceRecord, ProvinceRecord, RegionRecord, SectRecord, StandingRecord,
};
use sim_state::{Holder, MarketKey, SessionState, WorldDb};

use crate::actions::ActionCtx;
use crate::actions::abode_beasts::{handle_abode_op, handle_beast_colony_op};
use crate::actions::world_misc::{handle_auction_extra_op, handle_world_misc_op};

macro_rules! id_fn {
    ($name:ident, $ty:ty) => {
        fn $name(n: u32) -> $ty {
            <$ty>::from_u32(n).unwrap_or(<$ty>::new(NonZeroU32::MIN))
        }
    };
}
id_fn!(pid_of, PersonId);
id_fn!(lid_of, PlaceId);
id_fn!(rid_of, RegionId);
id_fn!(prid_of, ProvinceId);
id_fn!(sid_of, SectId);

fn test_gd() -> &'static GameData {
    static GD: OnceLock<GameData> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        match GameData::load(&FsAssetSource::new(dir, None)) {
            Ok(gd) => gd,
            Err(e) => {
                assert!(e.to_string().is_empty(), "failed to load GameData: {e}");
                GameData::default()
            }
        }
    })
}

fn assert_ack(rep: Reply) {
    assert!(
        matches!(rep, Reply::ActionAck { .. }),
        "expected ack, got {rep:?}"
    );
}

fn assert_err(rep: Reply, want: &str) {
    let got = match &rep {
        Reply::Error { error } => error.code.as_str(),
        _ => "",
    };
    assert_eq!(got, want, "unexpected reply {rep:?}");
}

struct TestEnv {
    gd: &'static GameData,
    db: WorldDb,
    session: SessionState,
    rng: GodotPcg32,
    observer_mode: bool,
    storyteller_preset: String,
    storyteller_overrides: BTreeMap<String, String>,
    watched_targets: OrdMap<String, String>,
    pinned_replays: Vec<String>,
    active_diagram_preset: String,
    pid: PersonId,
}

impl TestEnv {
    fn new(realm_index: i64, start_lt: f64) -> Self {
        let mut env = Self {
            gd: test_gd(),
            db: WorldDb::new(),
            session: SessionState {
                player_id: "p1".into(),
                ..Default::default()
            },
            rng: GodotPcg32::from_seed(42),
            observer_mode: false,
            storyteller_preset: "standard".into(),
            storyteller_overrides: BTreeMap::new(),
            watched_targets: OrdMap::new(),
            pinned_replays: Vec::new(),
            active_diagram_preset: "default".into(),
            pid: pid_of(1),
        };
        let _ = env.db.alloc_id("people");
        env.add_region_prov(1, "l1");
        env.add_place(1, "town", ("r1", "v1"), [10, 10], 1.0, true);
        env.db.upsert_person(
            env.pid,
            PersonRecord {
                id: "p1".into(),
                name: "Hero".into(),
                alive: true,
                is_player: true,
                realm_index,
                location_id: Some("l1".into()),
                home_id: Some("l1".into()),
                thien_phu: Some(ThienPhuRecord {
                    than_hon: 10.0,
                    ngo_tinh: 50.0,
                    ..Default::default()
                }),
                ..Default::default()
            },
        );
        env.db.ledger.set_player_id_raw(Some(env.pid));
        env.db.ledger.seed_balance(&Holder::Player, start_lt);
        env
    }

    fn add_region_prov(&mut self, n: u32, pl: &str) {
        let _ = self.db.alloc_id("regions");
        let _ = self.db.alloc_id("provinces");
        let (rk, vk) = (format!("r{n}"), format!("v{n}"));
        self.db.regions.insert_with_id(
            rid_of(n),
            RegionRecord {
                id: rk.clone(),
                name: rk.clone(),
                places: vec![pl.into()],
                ..Default::default()
            },
        );
        self.db.provinces.insert_with_id(
            prid_of(n),
            ProvinceRecord {
                id: vk.clone(),
                name: vk,
                region_id: rk,
                places: vec![pl.into()],
                ..Default::default()
            },
        );
    }

    fn add_place(
        &mut self,
        n: u32,
        kind: &str,
        (rid, prid): (&str, &str),
        tile: [i64; 2],
        density: f64,
        market: bool,
    ) {
        let _ = self.db.alloc_id("places");
        self.db.upsert_place(
            lid_of(n),
            PlaceRecord {
                id: format!("l{n}"),
                name: format!("Place {n}"),
                kind: Some(kind.into()),
                continent_id: Some(i64::from(n)),
                region_id: Some(rid.into()),
                province_id: Some(prid.into()),
                tile: Some(json!(tile)),
                density: Some(density),
                market: market.then_some(true),
                ..Default::default()
            },
        );
    }

    fn add_gp(&mut self, pl: &str, kind: &str, stage: i64, owner: &str) {
        self.db.great_projects.insert(
            pl.into(),
            GreatProjectRecord {
                id: pl.into(),
                place_id: pl.into(),
                kind: kind.into(),
                stage,
                owner_player_id: Some(owner.into()),
                ..Default::default()
            },
        );
    }

    fn ctx(&mut self) -> ActionCtx<'_> {
        ActionCtx {
            year: 200,
            season: 0,
            seed: 42,
            locale: "en",
            rng: &mut self.rng,
            session: &mut self.session,
            db: &mut self.db,
            game_data: Some(self.gd),
            template_lib: None,
            dao_graph: None,
            mastery_idx: None,
            way_catalog: None,
            observer_mode: &mut self.observer_mode,
            storyteller_preset: &mut self.storyteller_preset,
            storyteller_overrides: &mut self.storyteller_overrides,
            watched_targets: &mut self.watched_targets,
            pinned_replays: &mut self.pinned_replays,
            active_diagram_preset: &mut self.active_diagram_preset,
            known_replay_ids: Vec::new(),
            claims: None,
        }
    }

    fn reset_season(&mut self, used: f64) {
        self.session.season_time_used = used;
        if let Some(p) = self.db.people.get_mut(self.pid) {
            p.season_time_used = Some(used);
        }
    }

    fn add_item(&mut self, mut rec: ItemRecord) -> String {
        let Some(iid) = ItemId::from_u32(self.db.alloc_id("items")) else {
            return String::new();
        };
        rec.id = iid.to_string();
        self.db.upsert_item(iid, rec);
        iid.to_string()
    }

    fn add_mat(
        &mut self,
        kind: &str,
        tpl: &str,
        el: Option<&str>,
        r: Option<i64>,
        q: f64,
    ) -> String {
        self.add_item(ItemRecord {
            owner_id: Some("p1".into()),
            kind: Some(kind.into()),
            template_id: Some(tpl.into()),
            element: el.map(str::to_owned),
            rarity: r,
            qty: Some(q),
            ..Default::default()
        })
    }

    fn add_egg(
        &mut self,
        kind: &str,
        fam: Option<&str>,
        sp: Option<&str>,
        el: Option<&str>,
    ) -> String {
        self.add_item(ItemRecord {
            owner_id: Some("p1".into()),
            kind: Some(kind.into()),
            family_id: fam.map(str::to_owned),
            species_id: sp.map(str::to_owned),
            element: el.map(str::to_owned),
            qty: Some(1.0),
            ..Default::default()
        })
    }

    fn add_npc(&mut self, num: u32, name: &str, loc: &str) {
        let _ = self.db.alloc_id("people");
        let id = pid_of(num);
        self.db.upsert_person(
            id,
            PersonRecord {
                id: id.to_string(),
                name: name.into(),
                alive: true,
                location_id: Some(loc.into()),
                attitude: Some(json!(0)),
                ..Default::default()
            },
        );
    }

    fn abode(&mut self, op: &str, pl: Option<&str>, w: Option<&str>) -> Reply {
        let mut ctx = self.ctx();
        handle_abode_op(op, pl, w, None, None, None, &mut ctx)
    }

    fn abode_full(
        &mut self,
        op: &str,
        h: Option<&str>,
        pi: Option<u32>,
        stay: Option<u32>,
    ) -> Reply {
        let mut ctx = self.ctx();
        handle_abode_op(op, None, None, h, pi, stay, &mut ctx)
    }

    fn b0(&mut self, op: &str, e: &str) -> Reply {
        let mut ctx = self.ctx();
        handle_beast_colony_op(op, e, None, None, None, &[], &mut ctx)
    }

    fn bt(&mut self, op: &str, e: &str, t: &str, vi: Option<i32>) -> Reply {
        let mut ctx = self.ctx();
        handle_beast_colony_op(op, e, Some(t), vi, None, &[], &mut ctx)
    }

    fn bb(&mut self, op: &str, e: &str, vb: bool) -> Reply {
        let mut ctx = self.ctx();
        handle_beast_colony_op(op, e, None, None, Some(vb), &[], &mut ctx)
    }

    fn bm(&mut self, op: &str, e: &str, mats: &[String]) -> Reply {
        let mut ctx = self.ctx();
        handle_beast_colony_op(op, e, None, None, None, mats, &mut ctx)
    }

    fn auc(&mut self, op: &str, aid: &str, lid: Option<&str>, bid: Option<f64>) -> Reply {
        let mut ctx = self.ctx();
        handle_auction_extra_op(op, aid, lid, bid, None, &mut ctx)
    }

    fn m(&mut self, op: &str, t: &str, a: Option<&str>) -> Reply {
        let mut ctx = self.ctx();
        handle_world_misc_op(op, Some(t), a, None, false, &mut ctx)
    }

    fn mf(&mut self, op: &str, t: &str, f: bool) -> Reply {
        let mut ctx = self.ctx();
        handle_world_misc_op(op, Some(t), None, Some(f), false, &mut ctx)
    }

    fn bal(&self) -> f64 {
        self.db.ledger.balance(&Holder::Player)
    }
}

#[test]
fn open_abode_real_cost_object_schema_and_leave_roundtrip() {
    let mut env = TestEnv::new(2, 50_000.0);
    env.add_region_prov(2, "l2");
    env.add_place(2, "peak", ("r2", "v2"), [14, 14], 1.8, false);

    // 1. Formation build requires an active abode or residence (`RC-W5AR5-08`), and building
    //    inside a rented residence on non-abode town l1 must NOT create `qi["abode"]` (`RC5A-P0-09`).
    let _ = env.add_mat("material", "han_ngoc", None, Some(3), 5.0);
    assert_err(
        env.abode("formation_build", None, Some("tu_linh")),
        "no_abode",
    );
    if let Some(p) = env.db.people.get_mut(env.pid) {
        p.extras.insert("residence_grade".into(), json!(1));
    }
    assert_ack(env.abode("formation_build", None, Some("tu_linh")));
    assert!(
        env.db
            .places
            .get(lid_of(1))
            .and_then(|p| p.qi.as_ref()?.get("abode"))
            .is_none()
    );
    if let Some(p) = env.db.people.get_mut(env.pid) {
        p.extras.shift_remove("residence_grade");
    }

    // 2. Open cave abode at (15, 15): realm 2 -> round(5000 * 0.05) = 250 LT (NOT 1 LT!).
    env.reset_season(0.0);
    let bal0 = env.bal();
    assert_ack(env.abode("open_abode", Some("15,15"), None));
    assert!(((bal0 - env.bal()) - 250.0).abs() < 1e-6);
    assert!((env.session.season_time_used - 1.0).abs() < 1e-6);

    let abode_id = env
        .db
        .people
        .get(env.pid)
        .and_then(|p| p.home_id.clone())
        .unwrap_or_default();
    let abode_lid = sim_state::parse_prefixed_id::<PlaceId>("l", &abode_id).unwrap_or(lid_of(1));
    if let Some(pl) = env.db.places.get(abode_lid) {
        assert_eq!(pl.region_id.as_deref(), Some("r2"));
        assert_eq!(pl.province_id.as_deref(), Some("v2"));
        assert_eq!(pl.owner_key, Some(Value::String("p1".into())));
        let ab = pl.qi.as_ref().and_then(|q| q.get("abode"));
        assert!(ab.is_some_and(Value::is_object));
        assert_eq!(ab.and_then(|a| a.get("owner")?.as_str()), Some("p1"));
        assert_eq!(ab.and_then(|a| a.get("state")?.as_str()), Some("open"));
    }
    assert!(
        env.db
            .regions
            .get(rid_of(2))
            .is_some_and(|r| r.places.contains(&abode_id))
    );

    // 3. `raise_abode` rejects second paid raise in same season (`RC5A-P2-01`).
    env.reset_season(0.0);
    assert_ack(env.abode("raise_abode", None, None));
    assert_err(env.abode("raise_abode", None, None), "already_pending");

    // 4. `leave_abode` sets state == "left", marks owned GP pending_upkeep == -1, clears gp_access_toggles.
    env.add_gp(&abode_id, "tu_linh_dai_tran", 1, "p1");
    if let Some(p) = env.db.people.get_mut(env.pid) {
        p.gp_access_toggles = Some(json!({ abode_id.clone(): 800 }));
    }
    assert_ack(env.abode("leave_abode", None, None));
    let state_of = |db: &WorldDb| {
        db.places.get(abode_lid).and_then(|p| {
            p.qi.as_ref()?
                .get("abode")?
                .get("state")?
                .as_str()
                .map(str::to_owned)
        })
    };
    assert_eq!(state_of(&env.db).as_deref(), Some("left"));
    assert_eq!(
        env.db
            .great_projects
            .get(&abode_id)
            .and_then(|g| g.pending_upkeep.as_ref()?.as_i64()),
        Some(-1)
    );
    assert!(
        env.db
            .people
            .get(env.pid)
            .is_some_and(|p| p.gp_access_toggles.is_none())
    );

    // 5. `claim_abode` succeeds on left abode; `take_residence` leaves prior cave abode cleanly.
    assert!(sim_world::provinces::cave_abode::claim_abode(&mut env.db, env.pid, &abode_id).is_ok());
    let _ = env.db.set_person_location(env.pid, Some(lid_of(1)));
    env.reset_season(0.0);
    assert_ack(env.abode_full("take_residence", None, None, Some(1)));
    assert_eq!(state_of(&env.db).as_deref(), Some("left"));
}

#[test]
fn is_at_black_market_recognizes_all_three_y200_hubs() {
    let mut env = TestEnv::new(2, 50_000.0);
    for num in [35_u32, 42, 1064, 99] {
        env.add_place(num, "city", ("r1", "v1"), [1, 1], 1.0, false);
    }
    let named_k = env
        .gd
        .named_items
        .iter()
        .find(|(_, _, n)| !n.unique)
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_default();
    let mut ledgers = OrdMap::new();
    ledgers.insert("shadow_lots".into(), json!([
        { "id": "lot_l35", "place_id": "l35", "item_id": named_k, "price": 200.0, "tier": 1, "maker_id": "p77" },
        { "id": "lot_l42", "place_id": "l42", "item_id": named_k, "price": 200.0, "tier": 1, "maker_id": "p88" },
    ]));
    env.db.world.w_world_ledgers = Some(ledgers);

    for hub_num in [35_u32, 42, 1064] {
        let _ = env.db.set_person_location(env.pid, Some(lid_of(hub_num)));
        assert_err(
            env.auc("buy_shadow_lot", "", Some("missing"), None),
            "lot_not_found",
        );
    }
    let _ = env.db.set_person_location(env.pid, Some(lid_of(99)));
    assert_err(
        env.auc("buy_shadow_lot", "", Some("lot_l35"), None),
        "not_black_market",
    );

    // RC5A-P2-10: wrong hub rejected; valid lot sets typed `maker_id`.
    let _ = env.db.set_person_location(env.pid, Some(lid_of(35)));
    assert_err(
        env.auc("buy_shadow_lot", "", Some("lot_l42"), Some(250.0)),
        "wrong_hub",
    );
    assert_ack(env.auc("buy_shadow_lot", "", Some("lot_l35"), Some(250.0)));
    assert!(env.db.items_by_owner("p1").iter().any(|&iid| {
        env.db
            .items
            .get(iid)
            .is_some_and(|it| it.maker_id.as_deref() == Some("p77"))
    }));
}

#[test]
fn beast_colony_hatch_cap_feed_core_evolve_and_dead_guard() {
    let mut env = TestEnv::new(2, 50_000.0);
    let egg1 = env.add_egg("beast_egg", Some("wolf_hound"), None, Some("kim"));
    let egg2 = env.add_egg("beast_egg", Some("crane_raptor"), None, None);
    assert_ack(env.b0("hatch_beast", &egg1));
    assert_err(env.b0("hatch_beast", &egg2), "slots_full");

    let beast_id = env
        .db
        .people
        .get(env.pid)
        .and_then(|p| p.beasts.first()?.as_str().map(str::to_owned))
        .unwrap_or_default();
    let bid = beast_id.parse::<PersonId>().unwrap_or(pid_of(1));
    assert!(
        env.db
            .people
            .get(bid)
            .is_some_and(|b| b.linh_can.is_some() && b.bond_years == Some(0.0))
    );
    env.reset_season(0.0);
    assert_ack(env.b0("bind_natal_beast", &beast_id));
    assert!(env.db.people.get(bid).is_some_and(|b| {
        b.bond_years == Some(0.0) && !b.extras.contains_key("natal_bond_years")
    }));
    let ore = env.add_mat("material", "tinh_thiet", None, None, 1.0);
    let core = env.add_mat("material", "yeu_dan", None, Some(2), 2.0);
    let herb = env.add_mat("herb", "thiet_tuyen_thao", Some("kim"), None, 1.0);
    assert_err(
        env.bt("feed_beast_core", &beast_id, &ore, Some(1)),
        "not_monster_core",
    );
    assert_ack(env.bt("feed_beast_core", &beast_id, &core, Some(1)));
    assert_ack(env.bt("feed_beast_core", &beast_id, &herb, Some(1)));
    if let Some(b) = env.db.people.get_mut(bid) {
        b.stage = 3;
    }
    env.reset_season(0.0);
    assert_err(env.b0("advance_beast", &beast_id), "missing_materials");
    if let Some(b) = env.db.people.get_mut(bid) {
        b.alive = false;
    }
    assert_err(env.bb("toggle_beast_active", &beast_id, true), "beast_dead");
    // Colony hatch cap, IC-15 dormant wake via `set_colony_mode("combat")`, and material-gated `evolve_swarm`.
    let b1 = env.add_egg("insect_brood", None, Some("thiet_khai"), None);
    let b2 = env.add_egg("insect_brood", None, Some("han_tam"), None);
    env.reset_season(0.0);
    assert_ack(env.b0("hatch_insect", &b1));
    assert_err(env.b0("hatch_insect", &b2), "slots_full");
    assert_ack(env.bt("set_colony_mode", "col_1", "dormant", None));
    let bal_pre = env.bal();
    assert_ack(env.bt("set_colony_mode", "col_1", "combat", None));
    assert!(env.bal() < bal_pre);

    if let Some(p) = env.db.people.get_mut(env.pid)
        && let Some(Value::Array(cols)) = p.insect_colonies.as_mut()
        && let Some(obj) = cols.first_mut().and_then(Value::as_object_mut)
    {
        obj.insert("population".into(), json!(150));
        obj.insert("count".into(), json!(150));
    }
    env.reset_season(0.0);
    assert_err(env.b0("evolve_swarm", "col_1"), "missing_materials");
    let mat = env.add_mat("material", "tu_kim_sa", None, Some(4), 1.0);
    assert_ack(env.bm("evolve_swarm", "col_1", std::slice::from_ref(&mat)));
    assert!(
        sim_state::parse_prefixed_id::<ItemId>("i", &mat)
            .and_then(|id| env.db.items.get(id))
            .is_none()
    );
}

#[test]
fn barter_tier1_rejects_tier2_uniques_and_uses_v_appraised() {
    let mut env = TestEnv::new(2, 50_000.0);
    env.add_npc(2, "Merchant", "l1");
    let _ = env.add_item(ItemRecord {
        owner_id: Some("p2".into()),
        kind: Some("artifact".into()),
        tier: Some(3),
        grade: Some(4),
        unique: Some(true),
        value: Some(5000.0),
        qty: Some(1.0),
        ..Default::default()
    });
    assert_err(
        env.auc("barter_tier1", "", Some("p2"), Some(1.0)),
        "not_tier1",
    );

    let _ = env.add_item(ItemRecord {
        owner_id: Some("p2".into()),
        kind: Some("herb".into()),
        template_id: Some("ngung_khi_thao".into()),
        tier: Some(0),
        v_q0: Some(120.0),
        qty: Some(2.0),
        ..Default::default()
    });
    let bal0 = env.bal();
    assert_ack(env.auc("barter_tier1", "", Some("p2"), Some(1.0)));
    assert!(bal0 - env.bal() >= 132.0);

    for bad in [None, Some(0.5), Some(f64::NAN), Some(1e20)] {
        assert_err(env.auc("auction_proxy_bid", "c1", None, bad), "invalid_bid");
    }
}

#[test]
fn commission_gp_accepts_all_10_real_kinds_rejects_bogus() {
    let mut env = TestEnv::new(3, 5_000_000.0);
    env.add_place(10, "abode", ("r1", "v1"), [1, 1], 2.0, false);
    let _ = env.db.set_person_location(env.pid, Some(lid_of(10)));
    if let Some(p) = env.db.people.get_mut(env.pid) {
        p.home_id = Some("l10".into());
        p.abode_grade = Some(4);
    }
    for bogus in [
        "luyen_khi_cac",
        "ho_son_tran",
        "linh_duoc_vien",
        "thai_hu_kinh",
        "linh_mach",
    ] {
        assert_err(
            env.m("commission_own_great_project", "l10", Some(bogus)),
            "invalid_project_kind",
        );
    }
    for kind in [
        "tu_linh_dai_tran",
        "linh_mach_cu",
        "linh_dien",
        "thien_the",
        "thuong_hoi_quan",
        "hai_de",
        "ho_thanh_dai_tran",
        "tang_kinh_cac",
        "dan_lo",
        "tinh_that",
    ] {
        env.db.great_projects.shift_remove("l10");
        assert_ack(env.m("commission_own_great_project", "l10", Some(kind)));
        assert_eq!(
            env.db.great_projects.get("l10").map(|g| g.kind.as_str()),
            Some(kind)
        );
    }
}

#[test]
fn toggle_gp_access_enforces_auth_symmetrically() {
    let mut env = TestEnv::new(2, 10_000.0);
    env.add_gp("l1", "dan_lo", 2, "p99");
    assert_err(
        env.mf("toggle_great_project_access", "l1", true),
        "forbidden",
    );
    assert_err(
        env.mf("toggle_great_project_access", "l1", false),
        "forbidden",
    );

    if let Some(gp) = env.db.great_projects.get_mut("l1") {
        gp.owner_player_id = Some("p1".into());
    }
    for open in [true, false] {
        assert_ack(env.mf("toggle_great_project_access", "l1", open));
        assert_eq!(
            env.db
                .great_projects
                .get("l1")
                .and_then(|g| g.extras.get("public_access")?.as_bool()),
            Some(open)
        );
        assert_eq!(
            env.db
                .great_projects
                .get("l1")
                .and_then(|g| g.extras.get("access_open")?.as_bool()),
            Some(open)
        );
        // Owner public_access toggle must not mutate personal visitor pass `gp_access_toggles` (`T-044`).
        assert!(
            env.db
                .people
                .get(env.pid)
                .and_then(|p| p.gp_access_toggles.as_ref()?.get("l1"))
                .is_none()
        );
    }
}

#[test]
fn corroborate_clue_and_track_set_rumor_spend_lt_and_season() {
    let mut env = TestEnv::new(1, 0.0);
    env.add_npc(2, "Witness", "l1");
    env.session.knowledge.insert(
        "clues".into(),
        json!([{ "id": "clue_1", "corroborated": false }]),
    );
    let set_id = env
        .gd
        .items_sets
        .sets
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_default();
    assert!(!set_id.is_empty());
    // RC15-5A-23: nothing is charged while no lead exists; a market town then has one to sell.
    assert_err(env.m("track_set_rumor", &set_id, None), "no_lead");
    if let Some(pl) = env.db.places.get_mut(lid_of(1)) {
        pl.kind = Some("city".into());
    }

    assert_err(
        env.m("corroborate_discovery_clue", "clue_1", Some("p2")),
        "insufficient_stones",
    );
    assert_err(
        env.m("track_set_rumor", &set_id, None),
        "insufficient_stones",
    );

    env.db.ledger.seed_balance(&Holder::Player, 50.0);
    env.reset_season(0.95);
    assert_err(
        env.m("corroborate_discovery_clue", "clue_1", Some("p2")),
        "season_spent",
    );
    assert_err(env.m("track_set_rumor", &set_id, None), "season_spent");

    env.reset_season(0.0);
    let bal0 = env.bal();
    assert_ack(env.m("corroborate_discovery_clue", "clue_1", Some("p2")));
    assert!((env.session.season_time_used - 0.15).abs() < 1e-6);
    assert!((bal0 - env.bal() - 5.0).abs() < 1e-6);

    assert_ack(env.m("track_set_rumor", &set_id, None));
    assert!((env.session.season_time_used - 0.30).abs() < 1e-6);
    assert!((bal0 - env.bal() - 15.0).abs() < 1e-6);

    // RC5A-P1-10: expelled sect member rejected by `buy_sect_starter_companion`.
    env.db.sects.insert_with_id(
        sid_of(1),
        SectRecord {
            id: "s1".into(),
            key: "thien_xu".into(),
            name: "TX".into(),
            status: Some("active".into()),
            hq_place_id: Some("l1".into()),
            ..Default::default()
        },
    );
    let _ = env.db.set_person_sect(env.pid, Some(sid_of(1)));
    let mut ex = OrdMap::new();
    ex.insert("expelled_from_sect".into(), Value::Bool(true));
    env.db.standing.insert(
        "s1:p1".into(),
        StandingRecord {
            id: "s1:p1".into(),
            sect: "s1".into(),
            person: "p1".into(),
            standing: 0.0,
            contribution: 500.0,
            extras: ex,
        },
    );
    assert_err(
        env.m("buy_sect_starter_companion", "s1", Some("beast_egg")),
        "expelled",
    );
}

#[test]
fn abode_herbs_pay_seed_cost_uses_single_mk_pool_key() {
    let mut env = TestEnv::new(1, 500.0);
    let mut mk_fields = OrdMap::new();
    mk_fields.insert("sect_id".into(), Value::String("s1".into()));
    mk_fields.insert("regions".into(), json!(["r1"]));
    env.db.markets.insert(
        "mk:s1".into(),
        MarketRecord {
            id: "mk:s1".into(),
            fields: mk_fields,
        },
    );
    let s1_pool = Holder::Pool(MarketKey("s1".into()));
    let phantom = Holder::Pool(MarketKey("mk:s1".into()));
    env.db.ledger.seed_balance(&s1_pool, 1000.0);

    let herb_id = "ngung_khi_thao";
    let herbs = &env.gd.items_herbs.herbs;
    let seed_price = herbs.get_by_key(herb_id).map_or(5.0, |h| h.seed_price);
    let _ = env.add_item(ItemRecord {
        owner_id: Some("p1".into()),
        kind: Some("herb".into()),
        template_id: Some(herb_id.into()),
        qty: Some(1.0),
        age: Some(20.0),
        plot: Some(json!(0.0)),
        ..Default::default()
    });

    assert_ack(env.abode_full("harvest_and_replant", Some(herb_id), Some(0), None));
    assert!((env.db.ledger.balance(&s1_pool) - (1000.0 + seed_price)).abs() < 1e-6);
    assert!(env.db.ledger.balance(&phantom).abs() < 1e-6);
}
