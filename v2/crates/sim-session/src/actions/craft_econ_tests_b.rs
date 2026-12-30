//! Wave 13 Stage S2 Sub-Lane 5A unit tests (Part B: Alchemy, Claim-Box, Season Budget, Barter,
//! Herbs, Reattune). Covers `RC5A-P0-01`, `RC5A-P0-08`, `RC5A-P1-03`, `RC5A-P1-11`, `RC5A-P1-23`,
//! `RC5A-P2-03`, `RC5A-P2-09`, `IC-02`, `IC-03`.

use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireRequest};
use sim_core::{AuctionId, IdKey, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::records_entities::SkillEntryRecord;
use sim_data::{
    AuctionRecord, FsAssetSource, GameData, GreatProjectRecord, ItemRecord, PersonRecord,
    PlaceRecord, SectRecord,
};
use sim_rules::crafting::alchemy::{
    AlchemyCraftGdInput, KilnTerms, alchemy_config_from_gd, plan_craft_gd,
};
use sim_rules::crafting::refinery::{
    OP_REATTUNE_ART, OP_TEMPER_A, RefineRequest, compute_fuel, grade_power_mults_from_gd,
    tier_value_scales_from_gd,
};
use sim_state::{Holder, MoneyCause};
use sim_world::economy::market_eval::{cargo_capacity, item_weight_unit};

use crate::host::SimHost;

fn load_gd() -> Arc<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    Arc::new(GameData::load(&FsAssetSource::new(dir, None)).expect("load GameData"))
}

fn send_cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let bytes = serde_json::to_vec(&req).expect("serialize cmd");
    serde_json::from_slice(&host.post(&bytes)).expect("decode reply")
}

fn craft_cmd_qty(
    host: &mut SimHost,
    action: &str,
    recipe_id: &str,
    qty: u32,
    target: Option<&str>,
) -> Reply {
    send_cmd(
        host,
        Command::CraftAction {
            action: action.to_owned(),
            recipe_id: recipe_id.to_owned(),
            qty,
            target_item_id: target.map(str::to_owned),
            herb_picks: None,
        },
    )
}

fn craft_cmd(host: &mut SimHost, action: &str, recipe_id: &str, target: Option<&str>) -> Reply {
    craft_cmd_qty(host, action, recipe_id, 1, target)
}

fn assert_ack(r: &Reply, ctx: &str) {
    assert!(
        matches!(r, Reply::ActionAck { .. }),
        "{ctx}: expected ActionAck, got {r:?}"
    );
}

fn assert_err(r: &Reply, code: &str, ctx: &str) {
    assert!(
        matches!(r, Reply::Error { error } if error.code == code),
        "{ctx}: expected Error({code}), got {r:?}"
    );
}

fn make_host(gd: Arc<GameData>, seed: u64, stones: f64) -> (SimHost, PersonId) {
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    for (raw, id, name) in [(1_u32, "l1", "Jade Town"), (2_u32, "l2", "Distant Valley")] {
        host.db_mut().upsert_place(
            PlaceId::from_raw(raw).expect("pl"),
            PlaceRecord {
                id: id.to_owned(),
                name: name.to_owned(),
                kind: Some("town".to_owned()),
                market: Some(true),
                ..PlaceRecord::default()
            },
        );
    }
    let pid = PersonId::from_raw(1).expect("p1");
    host.db_mut().upsert_person(
        pid,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Alchemist".to_owned(),
            alive: true,
            is_player: true,
            age: 24.0,
            realm_index: 2,
            stage: 1,
            vitality: 1.0,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            linh_can: Some(json!({
                "elements": { "hoa": 80.0, "moc": 70.0, "tho": 60.0, "kim": 50.0, "thuy": 50.0 }
            })),
            ..PersonRecord::default()
        },
    );
    host.db_mut().switch_player(Some(pid));
    if stones > 0.0 {
        let _ = host.db_mut().ledger.mint(
            &Holder::Player,
            stones,
            &MoneyCause::Custom("test_seed".to_owned()),
        );
    }
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "one_life".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    host.year = 1200;
    host.season = 0;
    host.recompute_sim_hash();
    (host, pid)
}

fn add_herb(host: &mut SimHost, raw: u32, tpl: &str, age: f64, qty: f64) -> ItemId {
    let iid = ItemId::from_raw(raw).expect("herb");
    host.db_mut().upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            template_id: Some(tpl.to_owned()),
            name: Some(tpl.to_owned()),
            kind: Some("herb".to_owned()),
            owner_id: Some("p1".to_owned()),
            age: Some(age),
            qty: Some(qty),
            ..ItemRecord::default()
        },
    );
    iid
}

fn set_skill(host: &mut SimHost, pid: PersonId, key: &str, lv: i64) {
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        let sk = p.skills.get_or_insert_with(OrdMap::new);
        sk.insert(key.to_owned(), SkillEntryRecord { level: lv, xp: 0.0 });
    }
}

#[test]
fn alchemy_lv0_stretch_and_dan_lo_perk_parity() {
    let gd = load_gd();
    assert!(
        !alchemy_config_from_gd(&gd)
            .quality_grade_thresholds
            .is_empty()
    );

    // 1. Lv.0 alchemist stretch-crafting min_level=1 `tu_khi_dan` MUST succeed.
    let (mut host_nk, pid) = make_host(Arc::clone(&gd), 501, 2_000.0);
    set_skill(&mut host_nk, pid, "dan_dao", 0);
    add_herb(&mut host_nk, 10, "ngung_khi_thao", 10.0, 10.0);
    let bal_nk = host_nk.db().ledger.balance(&Holder::Player);
    assert_ack(
        &craft_cmd(&mut host_nk, "craft", "tu_khi_dan", None),
        "Lv.0 stretch craft",
    );
    let paid_nk = bal_nk - host_nk.db().ledger.balance(&Holder::Player);
    let xp_nk = host_nk
        .db()
        .people
        .get(pid)
        .and_then(|p| p.skills.as_ref()?.get("dan_dao"))
        .map_or(0.0, |s| s.xp);
    assert!(
        xp_nk >= 12.0,
        "dan_dao XP must scale from r_def.xp (got {xp_nk})"
    );

    // 2. Active intact Stage-3 sect-held `dan_lo` shifts quote & stays active on 0-fuel pills.
    let sid = SectId::from_raw(1).expect("s1");
    let setup_dan_lo = |h: &mut SimHost, refinement: i64| -> GreatProjectRecord {
        h.db_mut().upsert_sect(
            sid,
            SectRecord {
                id: "s1".to_owned(),
                name: "Kiln Sect".to_owned(),
                status: Some("active".to_owned()),
                ..SectRecord::default()
            },
        );
        if let Some(pl) = h.db_mut().places.get_mut(PlaceId::from_raw(1).expect("l1")) {
            pl.sect_id = Some("s1".to_owned());
        }
        let rec = GreatProjectRecord {
            place_id: "l1".to_owned(),
            kind: "dan_lo".to_owned(),
            standing_state: "intact".to_owned(),
            stage: 3,
            refinement,
            ..GreatProjectRecord::default()
        };
        h.db_mut()
            .great_projects
            .insert("l1".to_owned(), rec.clone());
        rec
    };

    let (mut host_k, pid_k) = make_host(Arc::clone(&gd), 501, 5_000.0);
    set_skill(&mut host_k, pid_k, "dan_dao", 0);
    let gp_k = setup_dan_lo(&mut host_k, 2);
    let fee_k = sim_world::provinces::compute_gp_use_fee(host_k.db(), Some(&gd), &gp_k, pid_k);
    assert!(fee_k > 0);
    add_herb(&mut host_k, 10, "ngung_khi_thao", 10.0, 10.0);
    let bal_k = host_k.db().ledger.balance(&Holder::Player);
    assert_ack(
        &craft_cmd(&mut host_k, "craft", "tu_khi_dan", None),
        "dan_lo craft",
    );
    let paid_k = bal_k - host_k.db().ledger.balance(&Holder::Player);
    assert!(
        paid_k > paid_nk,
        "dan_lo fee must apply (paid_k={paid_k}, paid_nk={paid_nk})"
    );
    assert!((host_k.db().ledger.balance(&Holder::Sect(sid)) - fee_k as f64).abs() < 1e-6);

    let bt_plan = plan_craft_gd(
        &gd,
        &AlchemyCraftGdInput {
            recipe_id: "truc_co_dan",
            skill_level: 2,
            hoa_purity: 80.0,
            ngo_tinh: 10.0,
            alchemy_success_stat: 0.0,
            alchemy_yield_bonus: 0,
            purse_lt: 2_000,
            kiln: KilnTerms {
                active: true,
                fee: 20,
                fuel_mult_gp: 0.85,
                craft_divider_pts: 12.0,
                alchemy_rho_bonus: 0.12,
            },
        },
    );
    assert!(bt_plan.ok && bt_plan.use_gp_kiln && bt_plan.fuel_cost == 0 && bt_plan.fee_lt == 20);

    let (mut host_bt, pid_bt) = make_host(Arc::clone(&gd), 505, 5_000.0);
    set_skill(&mut host_bt, pid_bt, "dan_dao", 2);
    let gp_bt = setup_dan_lo(&mut host_bt, 1);
    let expected_bt_fee =
        sim_world::provinces::compute_gp_use_fee(host_bt.db(), Some(&gd), &gp_bt, pid_bt);
    assert!(expected_bt_fee > 0);
    add_herb(&mut host_bt, 11, "hoang_tinh_sam", 45.0, 3.0);
    add_herb(&mut host_bt, 12, "hoa_linh_chi", 20.0, 5.0);
    let bal_bt = host_bt.db().ledger.balance(&Holder::Player);
    assert_ack(
        &craft_cmd(&mut host_bt, "craft", "truc_co_dan", None),
        "bt craft",
    );
    let paid_bt = (bal_bt - host_bt.db().ledger.balance(&Holder::Player)).round() as i64;
    assert_eq!(
        paid_bt, expected_bt_fee,
        "dan_lo must remain active on 0-fuel breakthrough pill"
    );
    assert!(
        (host_bt.db().ledger.balance(&Holder::Sect(sid)) - expected_bt_fee as f64).abs() < 1e-6
    );
    assert!(host_bt.db().ledger_gap().abs() < 1e-6);
}

#[test]
fn collect_claim_box_local_only_and_real_cargo_weight() {
    let gd = load_gd();
    let (mut host, pid) = make_host(Arc::clone(&gd), 202, 5_000.0);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 0;
    }
    let cap = cargo_capacity(host.db(), pid);
    let (local_id, remote_id) = (
        ItemId::from_raw(30).expect("l"),
        ItemId::from_raw(31).expect("r"),
    );
    let mut heavy = ItemRecord {
        id: "i30".to_owned(),
        template_id: Some("tinh_thiet".to_owned()),
        name: Some("Heavy Iron".to_owned()),
        kind: Some("ore".to_owned()),
        owner_id: Some("claim:l1:p1".to_owned()),
        qty: Some(1.0),
        ..ItemRecord::default()
    };
    let unit_w = item_weight_unit(&heavy).max(1);
    heavy.qty = Some((cap / unit_w + 5) as f64);
    host.db_mut().upsert_item(local_id, heavy);
    host.db_mut().upsert_item(
        remote_id,
        ItemRecord {
            id: "i31".to_owned(),
            template_id: Some("tinh_thiet".to_owned()),
            kind: Some("ore".to_owned()),
            owner_id: Some("claim:l2:p1".to_owned()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );

    assert_err(
        &send_cmd(
            &mut host,
            Command::CollectClaimBox {
                auction_id: None,
                item_ids: None,
            },
        ),
        "cargo_full",
        "overweight local claim",
    );
    assert_eq!(
        host.db()
            .items
            .get(local_id)
            .and_then(|i| i.owner_id.as_deref()),
        Some("claim:l1:p1")
    );

    if let Some(it) = host.db_mut().items.get_mut(local_id) {
        it.qty = Some(1.0);
    }
    assert_ack(
        &send_cmd(
            &mut host,
            Command::CollectClaimBox {
                auction_id: None,
                item_ids: None,
            },
        ),
        "local collect",
    );
    assert_eq!(
        host.db()
            .items
            .get(local_id)
            .and_then(|i| i.owner_id.as_deref()),
        Some("p1")
    );
    assert_eq!(
        host.db()
            .items
            .get(remote_id)
            .and_then(|i| i.owner_id.as_deref()),
        Some("claim:l2:p1")
    );

    // IC-02 live lot fallback `"lot_2"` + RC5A-P2-09 numeric bounds.
    add_herb(&mut host, 32, "ngung_khi_thao", 10.0, 1.0);
    if let Some(it) = host
        .db_mut()
        .items
        .get_mut(ItemId::from_raw(32).expect("i32"))
    {
        it.owner_id = None;
    }
    host.db_mut().upsert_auction(
        AuctionId::from_raw(1).expect("c1"),
        AuctionRecord {
            id: "c1".to_owned(),
            status: "open".to_owned(),
            place_id: "l1".to_owned(),
            place_name: "Jade Town".to_owned(),
            live_state: Some(json!({ "active": true, "lot_idx": 1, "current_bid": 100.0 })),
            lots: vec![
                json!({ "lot_id": "lot_1", "reserve": 50 }),
                json!({ "name": "Unnamed Lot 2", "item_id": "i32", "reserve": 100 }),
            ],
            ..AuctionRecord::default()
        },
    );
    for bad_bid in [0.5_f64, 1e16_f64, -5.0_f64] {
        let r = send_cmd(
            &mut host,
            Command::AuctionBid {
                auction_id: "c1".to_owned(),
                lot_id: "lot_2".to_owned(),
                bid_lt: bad_bid,
            },
        );
        assert_err(&r, "invalid_bid", "bad bid");
    }
    assert!(super::parse_positive_lt(f64::NAN).is_none());
    assert!(super::parse_positive_lt(f64::INFINITY).is_none());
    let ok_bid = send_cmd(
        &mut host,
        Command::AuctionBid {
            auction_id: "c1".to_owned(),
            lot_id: "lot_2".to_owned(),
            bid_lt: 120.0,
        },
    );
    assert_ack(&ok_bid, "live lot fallback lot_2");
}

#[test]
fn partial_season_time_rejects_overshoot_and_syncs_session() {
    let gd = load_gd();
    let (mut host, pid) = make_host(Arc::clone(&gd), 303, 5_000.0);
    add_herb(&mut host, 40, "ngung_khi_thao", 10.0, 10.0);
    host.db_mut().upsert_item(
        ItemId::from_raw(41).expect("m41"),
        ItemRecord {
            id: "i41".to_owned(),
            template_id: Some("han_ngoc".to_owned()),
            kind: Some("material".to_owned()),
            owner_id: Some("p1".to_owned()),
            rarity: Some(2),
            value: Some(200.0),
            qty: Some(4.0),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.6);
    }
    host.session_mut().season_time_used = 0.6;
    assert_err(
        &craft_cmd(&mut host, "craft", "tu_khi_dan", None),
        "season_spent",
        "0.6+1.0 craft",
    );
    let r_forge = send_cmd(
        &mut host,
        Command::RefiningOp {
            op: "custom_forge".to_owned(),
            item_id: None,
            recipe_id: Some("phi_kiem".to_owned()),
            tier: Some(1),
            material_ids: vec!["i41".to_owned()],
            extra_key: None,
            variant_elem: None,
            bound: None,
        },
    );
    assert_err(&r_forge, "season_spent", "0.6+1.0 forge");

    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    // RC15-5A-20: one brew fills the season; a second in one order needs Capability #10.
    assert_err(
        &craft_cmd_qty(&mut host, "craft", "tu_khi_dan", 2, None),
        "invalid_qty",
        "2 brews without Cap #10",
    );
    assert_ack(
        &craft_cmd(&mut host, "craft", "tu_khi_dan", None),
        "0.0+1.0 craft",
    );
    let p_used = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.season_time_used)
        .unwrap_or(0.0);
    assert!((p_used - 1.0).abs() < 1e-6);
    assert!((host.session().season_time_used - 1.0).abs() < 1e-6);
}

#[test]
fn barter_commit_refunds_item_side_tree_points() {
    let gd = load_gd();
    let (mut host, pid) = make_host(Arc::clone(&gd), 404, 1_000.0);
    host.db_mut().upsert_person(
        PersonId::from_raw(2).expect("p2"),
        PersonRecord {
            id: "p2".to_owned(),
            name: "Wandering Merchant".to_owned(),
            alive: true,
            age: 35.0,
            realm_index: 2,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            attitude: Some(json!(50)),
            ..PersonRecord::default()
        },
    );
    let (give_id, take_id) = (
        ItemId::from_raw(50).expect("50"),
        ItemId::from_raw(51).expect("51"),
    );
    for (iid, owner, base, val) in [
        (give_id, "p1", "phi_kiem", 300.0),
        (take_id, "p2", "khien", 100.0),
    ] {
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                name: Some(base.to_owned()),
                kind: Some("artifact".to_owned()),
                base: Some(base.to_owned()),
                owner_id: Some(owner.to_owned()),
                bound: Some(false),
                tier: Some(2),
                grade: Some(1),
                value: Some(val),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.tree_points = Some(2);
        p.side_tree_ranks = Some(json!({
            "item:i50": { "node_a": 2, "node_b": 1 },
            "other:keep": { "node_c": 1 }
        }));
    }
    let rep = send_cmd(
        &mut host,
        Command::BarterCommit {
            partner_id: "p2".to_owned(),
            give_item_ids: vec!["i50".to_owned()],
            take_item_ids: vec!["i51".to_owned()],
            player_boot_lt: 0.0,
            npc_boot_lt: 0.0,
        },
    );
    assert_ack(&rep, "barter_commit");
    assert_eq!(
        host.db()
            .items
            .get(give_id)
            .and_then(|i| i.owner_id.as_deref()),
        Some("p2")
    );
    assert_eq!(
        host.db()
            .items
            .get(take_id)
            .and_then(|i| i.owner_id.as_deref()),
        Some("p1")
    );
    let p = host.db().people.get(pid).expect("p1");
    assert_eq!(
        p.tree_points,
        Some(5),
        "must refund 3 item side-tree points"
    );
    let ranks = p
        .side_tree_ranks
        .as_ref()
        .and_then(Value::as_object)
        .expect("ranks");
    assert!(!ranks.contains_key("item:i50") && ranks.contains_key("other:keep"));
}

#[test]
fn herbs_float_plot_cap14_and_qty_guards() {
    let gd = load_gd();
    let (mut host, pid) = make_host(Arc::clone(&gd), 606, 500.0);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 0;
        p.abode_grade = Some(1);
        p.location_id = Some("l2".to_owned());
        p.home_id = Some("l1".to_owned());
        p.capabilities = Some(json!([14]));
    }
    let existing = ItemId::from_raw(70).expect("h70");
    host.db_mut().upsert_item(
        existing,
        ItemRecord {
            id: "i70".to_owned(),
            template_id: Some("ngung_khi_thao".to_owned()),
            kind: Some("herb".to_owned()),
            owner_id: Some("p1".to_owned()),
            plot: Some(json!(0.0)),
            age: Some(12.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    for (raw, tpl, rar) in [
        (71_u32, "van_nien_moc_linh", 5_i64),
        (72, "ngung_khi_thao", 1),
    ] {
        let iid = ItemId::from_raw(raw).expect("seed");
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                template_id: Some(tpl.to_owned()),
                kind: Some("seed".to_owned()),
                owner_id: Some("p1".to_owned()),
                rarity: Some(rar),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
    }
    assert!(matches!(
        craft_cmd(&mut host, "plant", "van_nien_moc_linh", None),
        Reply::Error { .. }
    ));
    assert!(matches!(
        craft_cmd(&mut host, "plant", "ngung_khi_thao", Some("0")),
        Reply::Error { .. }
    ));
    assert_ack(
        &craft_cmd(&mut host, "plant", "ngung_khi_thao", None),
        "Cap #14 remote plant",
    );
    assert_ack(
        &craft_cmd(&mut host, "harvest", "0", Some("0")),
        "Cap #14 remote harvest",
    );
    let harvested = host.db().items.get(existing).expect("harvested");
    assert!(harvested.plot.is_none() && harvested.value.unwrap_or(0.0) > 0.0);
}

#[test]
fn reattune_art_uses_reattune_recipe_not_temper_a() {
    let mut gd_owned = (*load_gd()).clone();
    gd_owned.crafting_refining.config.insert(
        "reattune_art_fuel_mult".to_owned(),
        sim_data::DataVal::Float(0.9),
    );
    let gd = Arc::new(gd_owned);
    let (mut host, pid) = make_host(Arc::clone(&gd), 123, 20_000.0);
    set_skill(&mut host, pid, "luyen_khi", 7);
    if let Some(pl) = PlaceId::from_raw(1).and_then(|l| host.db_mut().places.get_mut(l)) {
        pl.qi = Some(json!({ "layer1": { "p1": { "earth_fire_furnace": { "level": 4 } } } }));
    }
    for (raw, grade, art) in [(60_u32, 2_i64, None), (61, 3, Some("hoa_cau"))] {
        let iid = ItemId::from_raw(raw).expect("art");
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                kind: Some("artifact".to_owned()),
                base: Some("phi_kiem".to_owned()),
                owner_id: Some("p1".to_owned()),
                element: Some("kim".to_owned()),
                tier: Some(1),
                grade: Some(grade),
                attack: Some(25.0),
                arts: art.map(|a| json!([a])),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
    }
    let r_low = send_cmd(
        &mut host,
        Command::RefiningOp {
            op: "reattune_masterwork_art".to_owned(),
            item_id: Some("i60".to_owned()),
            recipe_id: None,
            tier: None,
            material_ids: Vec::new(),
            extra_key: None,
            variant_elem: None,
            bound: None,
        },
    );
    assert_err(&r_low, "grade_too_low", "grade 2");
    host.db_mut().upsert_item(
        ItemId::from_raw(62).expect("m62"),
        ItemRecord {
            id: "i62".to_owned(),
            template_id: Some("han_ngoc".to_owned()),
            kind: Some("material".to_owned()),
            owner_id: Some("p1".to_owned()),
            rarity: Some(3),
            value: Some(500.0),
            qty: Some(2.0),
            ..ItemRecord::default()
        },
    );
    let make_req = |op: &str| {
        let v_req = sim_rules::crafting::refinery::required_v_struct(&gd, 1, op, 3).max(1) as f64;
        RefineRequest {
            op: op.to_owned(),
            base_id: "phi_kiem".to_owned(),
            base_value: 20.0,
            tier: 1,
            from_tier: 1,
            grade: 3,
            rho: (500.0 / v_req).max(1.0),
            hoa_purity: 80.0,
            furnace_level_eff: 4,
            tier_value_scales: tier_value_scales_from_gd(&gd),
            grade_power_mults: grade_power_mults_from_gd(&gd),
            ..RefineRequest::default()
        }
    };
    let expected_fuel = compute_fuel(&gd, &make_req(OP_REATTUNE_ART), 1.0).max(0);
    let temper_fuel = compute_fuel(&gd, &make_req(OP_TEMPER_A), 1.0).max(0);
    assert_ne!(expected_fuel, temper_fuel);
    let bal_before = host.db().ledger.balance(&Holder::Player);
    let rep = send_cmd(
        &mut host,
        Command::RefiningOp {
            op: "reattune_masterwork_art".to_owned(),
            item_id: Some("i61".to_owned()),
            recipe_id: None,
            tier: None,
            material_ids: vec!["i62".to_owned()],
            extra_key: None,
            variant_elem: None,
            bound: None,
        },
    );
    assert_ack(&rep, "reattune");
    let paid = (bal_before - host.db().ledger.balance(&Holder::Player)).round() as i64;
    assert_eq!(
        paid, expected_fuel,
        "must debit OP_REATTUNE_ART fuel, not OP_TEMPER_A"
    );
    assert_eq!(
        host.db().people.get(pid).and_then(|p| p.season_time_used),
        Some(1.0)
    );
    assert!((host.session().season_time_used - 1.0).abs() < 1e-6);
    assert_eq!(
        host.db()
            .items
            .get(ItemId::from_raw(62).expect("m"))
            .and_then(|i| i.qty),
        Some(1.0)
    );
    let xp_now = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.skills.as_ref()?.get("luyen_khi"))
        .map_or(0.0, |s| s.xp);
    assert!(xp_now > 0.0);
}
