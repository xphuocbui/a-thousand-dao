//! Wave 17 Sub-Lane `3A-world-econ-auctions` mandatory regression suite (`sim-world`).
//!
//! Covers all 4 canonical `3A` RCs (`RC17-3A-01..04`) and contract `IC-W17-M2-08`.

#[path = "common/econ_prune.rs"]
mod common;

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{AuctionId, ItemId, OrdMap, gmath};
use sim_data::{FsAssetSource, GameData, ItemRecord};
use sim_state::{Holder, WorldDb, parse_prefixed_id};
use sim_world::auctions::{create_announced_auction, npc_reserve_of, resolve_auction_npc_only};
use sim_world::economy::goods::{GoodsCatalogue, goods_catalogue};
use sim_world::economy::{
    bulk_buy, init_economy_from_gd, market_unit_price, v_appraised, vault_owner,
};

use self::common::{id_or_min, make_sandbox_db};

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

fn load_gd() -> GameData {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = GameData::load(&FsAssetSource::new(&dir, None)).must();
    init_economy_from_gd(&gd);
    gd
}

fn insert_vault_item(
    db: &mut WorldDb,
    place_id: &str,
    mut rec: ItemRecord,
    vault_seq: i64,
) -> ItemId {
    let raw = db.alloc_id("items");
    let iid: ItemId = id_or_min(raw);
    rec.id = iid.to_string();
    rec.owner_id = Some(vault_owner(place_id));
    rec.qty = Some(1.0);
    rec.extras.insert("vault_seq".to_owned(), json!(vault_seq));
    db.upsert_item(iid, rec);
    iid
}

#[test]
fn rc17_3a_01_market_artifact4_to_6_catalogue_and_reject_uncatalogued_crafted() {
    let gd = load_gd();
    let cat = GoodsCatalogue::from_game_data(&gd);

    // Tier-1 bulk artifact classes (`artifact2..3`, no phantom `artifact1`) resolve strictly to common gear (`tier <= 1 && grade <= 2`).
    assert!(
        cat.class_good("artifact1").is_none(),
        "phantom artifact1 must not exist on Tier-1 bulk shelves (`RC19-3A-04`)"
    );
    for (cid, min_val) in [("artifact2", 20.0), ("artifact3", 150.0)] {
        let g = cat.class_good(cid).must();
        assert_eq!(
            g.item_kind, "artifact",
            "{cid} must resolve to artifact kind"
        );
        assert!(
            g.unit_value >= min_val,
            "{cid} unit_value {} must be >= {min_val}",
            g.unit_value
        );
        assert!(
            cat.artifact_base_value(&g.template_id).is_some(),
            "{cid} template_id {} must be a real base in items_artifacts.json",
            g.template_id
        );
        assert!(
            g.tier <= 1 && g.grade <= 2,
            "{cid} must stay Tier-1 common gear (`tier <= 1 && grade <= 2`), got tier={} grade={}",
            g.tier,
            g.grade
        );
    }

    // Tier-2 macro artifact classes (`artifact4..6`) remain in macro `class_unit_value` at authored
    // Tier-4..6 scale, but are excluded from Tier-1 bulk shelves (`class_good == None`, `RC18-3A-02`).
    let mut prev_v = 0.0_f64;
    for (cid, min_val) in [
        ("artifact4", 1_500.0),
        ("artifact5", 8_000.0),
        ("artifact6", 60_000.0),
    ] {
        assert!(
            cat.class_good(cid).is_none(),
            "{cid} must be excluded from Tier-1 bulk shelf class_good"
        );
        let v = cat.class_unit_value(cid).must();
        assert!(
            v >= min_val && v > prev_v,
            "{cid} macro class_unit_value {v} must be monotonic and >= {min_val}"
        );
        prev_v = v;
    }

    let (mut db, p1_opt, _, _, _, _) = make_sandbox_db(true);
    let p1 = p1_opt.must();
    db.ledger.seed_balance(&Holder::Player, 500_000.0);
    if let Some(m) = db.markets.get_mut("mk:s1") {
        m.fields.insert(
            "crafted".to_owned(),
            json!({
                "artifact3": {"kind": "artifact", "p": 1.0, "s": 5_000.0},
                "artifact4": {"kind": "artifact", "p": 1.9192, "s": 100_000.0, "v_ref": 3_360.0},
                "artifact5": {"kind": "artifact", "p": 1.6026, "s": 250_000.0, "v_ref": 19_000.0},
                "artifact6": {"kind": "artifact", "p": 2.0706, "s": 500_000.0, "v_ref": 125_400.0},
                "artifact9": {"kind": "artifact", "p": 1.0, "s": 5000.0}
            }),
        );
    }

    // Tier-2 `artifact4..6` and uncatalogued `artifact9` MUST be rejected on Tier-1 bulk shelves (`not_for_sale`).
    for cid in ["artifact4", "artifact5", "artifact6", "artifact9"] {
        assert!(
            market_unit_price(&db, "l1", cid, true).is_none(),
            "{cid} must not quote on Tier-1 bulk market"
        );
        let bad_buy = bulk_buy(&mut db, p1, "l1", cid, 1, 0.0);
        assert!(
            !bad_buy.ok && bad_buy.reason == "not_for_sale",
            "{cid} must fail not_for_sale, got {bad_buy:?}"
        );
    }
    assert!(db.items_by_owner("p1").is_empty());

    // Stocked Tier-1 `artifact3` succeeds and grants a real template-backed common artifact with combat stats.
    let ok_buy = bulk_buy(&mut db, p1, "l1", "artifact3", 1, 0.0);
    assert!(ok_buy.ok, "stocked artifact3 buy failed: {ok_buy:?}");
    let bought_ids = db.items_by_owner("p1");
    assert_eq!(bought_ids.len(), 1);
    let bought = db.items.get(bought_ids[0]).must();
    assert_ne!(bought.template_id.as_deref(), Some("artifact3"));
    assert!(bought.tier.unwrap_or(99) <= 1);
    assert!(bought.grade.unwrap_or(99) <= 2);
    assert!(bought.base.is_some());
    assert!(bought.value.unwrap_or(0.0) >= 150.0);
    assert!(bought.attack.unwrap_or(0.0) > 0.0 || bought.defense.unwrap_or(0.0) > 0.0);
}

#[test]
fn rc17_3a_02_curated_phu_bao_sealed_art_pricing_and_pattern_values() {
    let _gd = load_gd();
    let cat = goods_catalogue().must();

    assert!(
        !cat.curated.phu_bao_seal_arts.is_empty(),
        "phu_bao_seal_arts must populate from live gd.combat_arts"
    );
    assert_eq!(cat.curated.phu_bao_value(2), 6_300.0);
    assert_eq!(cat.curated.phu_bao_value(3), 36_000.0);
    assert_eq!(cat.curated.phu_bao_pattern_value(2, 4, true), 2_400.0);
    assert_eq!(cat.curated.phu_bao_pattern_value(3, 5, true), 6_000.0);
    assert_eq!(cat.curated.phu_bao_pattern_value(4, 6, true), 12_000.0);

    let mut city_pb_count = 0usize;
    let mut gs_pb_count = 0usize;
    let mut pb_pattern_prices: Vec<(i64, f64)> = Vec::new();

    for (is_gs, pkind) in [(false, "city"), (true, "great_seat")] {
        let (mut db, _, _, _, _, l1) = make_sandbox_db(false);
        if let Some(pl) = db.places.get_mut(l1) {
            pl.kind = Some(pkind.to_owned());
        }
        for seed in 1_u64..=40 {
            let auc_id = create_announced_auction(&mut db, "l1", 10, 14, 4, seed * 37).must();
            let aid: AuctionId = parse_prefixed_id("c", &auc_id).must();
            let item_ids: Vec<ItemId> = db
                .auctions
                .get(aid)
                .must()
                .lots
                .iter()
                .filter_map(|l| l.get("item_id").and_then(Value::as_str))
                .filter_map(|s| s.parse::<ItemId>().ok())
                .collect();
            for iid in item_ids {
                let it = db.items.get(iid).must();
                if it.is_phu_bao == Some(true) {
                    assert_ne!(it.template_id.as_deref(), Some("phu_bao_ancient"));
                    assert_eq!(it.template_id.as_deref(), Some("phu_bao"));
                    assert!(
                        it.sealed_art_id.as_deref().is_some_and(|s| !s.is_empty()),
                        "curated phu_bao must carry sealed_art_id"
                    );
                    assert!(
                        it.sealed_element.as_deref().is_some_and(|s| !s.is_empty()),
                        "curated phu_bao must carry sealed_element"
                    );
                    assert_eq!(it.element, it.sealed_element);
                    assert_eq!(it.blind_auto_arm, Some(false));
                    if is_gs {
                        assert_eq!(it.tier, Some(3));
                        assert_eq!(it.rarity, Some(5));
                        assert_eq!(it.value, Some(36_000.0));
                        gs_pb_count += 1;
                    } else {
                        assert_eq!(it.tier, Some(2));
                        assert_eq!(it.rarity, Some(4));
                        assert_eq!(it.value, Some(6_300.0));
                        city_pb_count += 1;
                    }
                } else if it.kind.as_deref() == Some("talisman_pattern")
                    && it.is_phu_bao_pattern == Some(true)
                {
                    let th = it.tier_hint.as_ref().and_then(Value::as_i64).must();
                    let val = it.value.must();
                    let expected = match th {
                        2 => 2_400.0,
                        3 => 6_000.0,
                        _ => 12_000.0,
                    };
                    assert_eq!(
                        val, expected,
                        "Phù Bảo pattern T{th} must price at {expected}, got {val}"
                    );
                    pb_pattern_prices.push((th, val));
                }
            }
        }
    }

    assert!(city_pb_count > 0, "expected >= 1 curated city phu_bao lot");
    assert!(
        gs_pb_count > 0,
        "expected >= 1 curated great_seat phu_bao lot"
    );
    assert!(
        !pb_pattern_prices.is_empty(),
        "expected >= 1 curated phu_bao talisman_pattern lot"
    );
}

#[test]
fn rc17_3a_03_periodic_auction_npc_consignments_vault_filters_and_era_mult() {
    let _gd = load_gd();
    let (mut db, _, p2, p3, s1, l1) = make_sandbox_db(false);
    // Use a non-great-seat city venue so permanent pills in vault are filtered out.
    if let Some(pl) = db.places.get_mut(l1) {
        pl.kind = Some("city".to_owned());
    }
    // Give bidder p2 realm 3 and deep cash so p2 wins the NPC consigned Tier-2 artifact.
    if let Some(npc2) = db.people.get_mut(p2) {
        npc2.realm_index = 3;
    }
    db.ledger.seed_balance(&Holder::Npc(p2), 100_000.0);

    // Regional NPC p3 (realm 1) holds a surplus Tier-2 artifact (tier 2 > realm 1).
    let raw_surplus = db.alloc_id("items");
    let surplus_iid: ItemId = id_or_min(raw_surplus);
    db.upsert_item(
        surplus_iid,
        ItemRecord {
            id: surplus_iid.to_string(),
            owner_id: Some(p3.to_string()),
            kind: Some("artifact".to_owned()),
            base: Some("phi_kiem".to_owned()),
            template_id: Some("phi_kiem".to_owned()),
            name: Some("Surplus Spirit Sword".to_owned()),
            tier: Some(2),
            grade: Some(3),
            value: Some(3_360.0),
            v_q0: Some(3_360.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );

    // Vault items: 1 valid storage ring, 1 sect heirloom (excluded), 1 permanent pill (excluded at city), 1 T2 junk (excluded).
    let valid_vault = insert_vault_item(
        &mut db,
        "l1",
        ItemRecord {
            kind: Some("storage".to_owned()),
            template_id: Some("storage_r3".to_owned()),
            name: Some("Vault Ring".to_owned()),
            rarity: Some(3),
            value: Some(1_200.0),
            v_q0: Some(1_200.0),
            ..ItemRecord::default()
        },
        1,
    );
    let mut heirloom_extras = OrdMap::new();
    heirloom_extras.insert("sect_owner_id".to_owned(), json!("s1"));
    let heirloom_vault = insert_vault_item(
        &mut db,
        "l1",
        ItemRecord {
            kind: Some("artifact".to_owned()),
            template_id: Some("phi_kiem".to_owned()),
            name: Some("Sect Heirloom".to_owned()),
            tier: Some(2),
            grade: Some(3),
            value: Some(3_000.0),
            v_q0: Some(3_000.0),
            extras: heirloom_extras,
            ..ItemRecord::default()
        },
        2,
    );
    let mut perm_extras = OrdMap::new();
    perm_extras.insert("max_uses".to_owned(), json!(1));
    let perm_pill_vault = insert_vault_item(
        &mut db,
        "l1",
        ItemRecord {
            kind: Some("pill".to_owned()),
            template_id: Some("dien_tho_dan".to_owned()),
            name: Some("Longevity Pill".to_owned()),
            rarity: Some(4),
            value: Some(4_000.0),
            v_q0: Some(4_000.0),
            extras: perm_extras,
            ..ItemRecord::default()
        },
        3,
    );
    let junk_vault = insert_vault_item(
        &mut db,
        "l1",
        ItemRecord {
            kind: Some("artifact".to_owned()),
            template_id: Some("phi_kiem".to_owned()),
            name: Some("Low Grade T2 Junk".to_owned()),
            tier: Some(2),
            grade: Some(0),
            value: Some(1_200.0),
            v_q0: Some(1_200.0),
            ..ItemRecord::default()
        },
        4,
    );

    let auc_id = create_announced_auction(&mut db, "l1", 10, 14, 4, 777).must();
    let aid: AuctionId = parse_prefixed_id("c", &auc_id).must();
    let auc = db.auctions.get(aid).must().clone();

    // (c) Vault carryover includes valid_vault and excludes heirloom, city perm pill, and T2 junk.
    let lot_item_ids: Vec<&str> = auc
        .lots
        .iter()
        .filter_map(|l| l.get("item_id").and_then(Value::as_str))
        .collect();
    assert!(lot_item_ids.contains(&valid_vault.to_string().as_str()));
    assert!(!lot_item_ids.contains(&heirloom_vault.to_string().as_str()));
    assert!(!lot_item_ids.contains(&perm_pill_vault.to_string().as_str()));
    assert!(!lot_item_ids.contains(&junk_vault.to_string().as_str()));

    // (d) Vault carryover item MUST set `consignor_id: None` (never `Some("")`).
    let vault_item = db.items.get(valid_vault).must();
    assert_eq!(
        vault_item.consignor_id, None,
        "vault carryover must not write Some(\"\") into consignor_id"
    );

    // (a) NPC surplus lot is consigned with source == "npc", consignor_id == "p3", reserve == npc_reserve_of(v_app).
    let npc_lot = auc
        .lots
        .iter()
        .find(|l| l.get("source").and_then(Value::as_str) == Some("npc"))
        .must();
    assert_eq!(
        npc_lot.get("consignor_id").and_then(Value::as_str),
        Some("p3")
    );
    let consigned_iid: ItemId = npc_lot
        .get("item_id")
        .and_then(Value::as_str)
        .must()
        .parse()
        .must();
    assert_eq!(consigned_iid, surplus_iid);
    let expected_v = v_appraised(db.items.get(surplus_iid).must());
    assert_eq!(
        npc_lot.get("reserve").and_then(Value::as_i64),
        Some(npc_reserve_of(expected_v))
    );
    assert_eq!(
        db.items.get(surplus_iid).must().consignor_id.as_deref(),
        Some("p3")
    );

    // (b) Clearing the auction credits holding sect `s1.auction_fee_income > 0.0`.
    if let Some(a_mut) = db.auctions.get_mut(aid) {
        a_mut.status = "open".to_owned();
    }
    let report = resolve_auction_npc_only(&mut db, aid, 14, None, false);
    let npc_res = report
        .settled_lots
        .iter()
        .find(|r| r.item_id == surplus_iid.to_string())
        .must();
    assert_eq!(npc_res.status, "sold", "NPC surplus lot should clear");
    assert!(
        npc_res.fee_eff > 0,
        "NPC lot must generate positive fee_eff"
    );
    let fee_income = db.sects.get(s1).must().auction_fee_income.unwrap_or(0.0);
    assert!(
        fee_income > 0.0,
        "holding sect auction_fee_income must be > 0.0 after NPC lot clears, got {fee_income}"
    );

    // (e) Era `auction_mult = 1.5` scales `n_lots` deterministically vs `1.0`.
    let (mut db_base, _, _, _, _, _) = make_sandbox_db(false);
    let base_auc_id = create_announced_auction(&mut db_base, "l1", 10, 14, 4, 999).must();
    let base_aid: AuctionId = parse_prefixed_id("c", &base_auc_id).must();
    let base_n = db_base.auctions.get(base_aid).must().lots.len();

    let (mut db_era, _, _, _, _, _) = make_sandbox_db(false);
    let mut ledgers = OrdMap::new();
    ledgers.insert("eras".to_owned(), json!({"auction_mult": 1.5}));
    db_era.world.w_world_ledgers = Some(ledgers);
    let era_auc_id = create_announced_auction(&mut db_era, "l1", 10, 14, 4, 999).must();
    let era_aid: AuctionId = parse_prefixed_id("c", &era_auc_id).must();
    let era_n = db_era.auctions.get(era_aid).must().lots.len();
    let expected_n = gmath::round((base_n as f64) * 1.5).max(1.0) as usize;
    assert_eq!(
        era_n, expected_n,
        "era auction_mult=1.5 must scale n_lots from {base_n} to {expected_n}, got {era_n}"
    );
}

#[test]
fn rc17_3a_04_great_seat_periodic_auction_not_sealed_screen() {
    let _gd = load_gd();
    let (mut db, _, _, _, _, l1) = make_sandbox_db(false);

    // Regular Great-Seat periodic auction (`continent_id = None`, not grand venue #50).
    if let Some(pl) = db.places.get_mut(l1) {
        pl.kind = Some("great_seat".to_owned());
        pl.continent_id = None;
        pl.name = "Jade Peak Seat".to_owned();
    }
    let reg_id = create_announced_auction(&mut db, "l1", 10, 14, 4, 101).must();
    let reg_aid: AuctionId = parse_prefixed_id("c", &reg_id).must();
    let reg_auc = db.auctions.get(reg_aid).must();
    assert!(reg_auc.is_great_seat);
    assert_eq!(reg_auc.grand_venue_id, -1);
    assert!(
        !reg_auc.sealed_screen,
        "regular Great-Seat periodic auction must have sealed_screen == false"
    );

    // Grand Venue #50 (*Vật Hoa Thị*) still resolves `sealed_screen == true`.
    if let Some(pl) = db.places.get_mut(l1) {
        pl.kind = Some("market".to_owned());
        pl.continent_id = Some(50);
        pl.name = "Vật Hoa Thị".to_owned();
    }
    let gv_id = create_announced_auction(&mut db, "l1", 10, 14, 4, 102).must();
    let gv_aid: AuctionId = parse_prefixed_id("c", &gv_id).must();
    let gv_auc = db.auctions.get(gv_aid).must();
    assert_eq!(gv_auc.grand_venue_id, 50);
    assert!(
        gv_auc.sealed_screen,
        "Grand Venue #50 must retain sealed_screen == true"
    );
}
