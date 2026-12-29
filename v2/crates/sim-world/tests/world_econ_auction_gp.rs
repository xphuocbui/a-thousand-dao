//! Wave 3a Lane 3A-1 auction, abode, barter & great-project verification suite (split from `world_econ_prune.rs` per `RC03-P3-08`):
//! - 200-case proptest on multi-season economy/auction/consignment conservation
//! - Mutation Bug #5 (`64b8fa496`) reserve re-check at settle
//! - Strict per-lot `release_fee` ordering (never bulk at auction start)
//! - Non-player detach edge case (`cleanup_for_detach` & `refund_person_deposit`)
//! - `S7b_auctions` never auto-resolves player-involved open auctions
//! - Abode density preservation, barter, pavilion & `tinh_that` scar mitigation.

#[path = "common/econ_prune.rs"]
mod common;

use proptest::prelude::*;
use sim_core::{AuctionId, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{GameData, GreatProjectRecord, PlaceRecord};
use sim_state::{FeeLotKey, Holder, MarketKey};
use sim_world::auctions::{
    Finalist, LotSettleCtx, PENDING_REFUND_KEY, auto_resolve_open_auctions, cancel_consignment,
    cleanup_for_detach, consign_auction_item, effective_stagger_mod, reconcile_player_refunds,
    refund_person_deposit, settle_lot, tick_world_season,
};
use sim_world::economy::{
    appraise_barter, barter_commit, bulk_buy, bulk_sell, buy_showcase, economy_config,
    pawn_item_desk, s1_begin_season, s7_economy, showcase_owner, try_s7a_money,
};
use sim_world::provinces::{
    claim_abode, grade_cost, h_red, home_array_density, leave_abode, s6_abode, s6_map_change,
    s6_map_prod, s6_provinces, scar, set_home_array_density,
};
use sim_world::pruning::{PruneConfig, s11_prune};

use self::common::{add_announced_auction, add_artifact, make_sandbox_db};

#[test]
fn mutation_bug_5_rechecks_reserve_floor_at_settle_after_sect_clamp() {
    let (mut db, player, p2, _p3, s1, _l1) = make_sandbox_db(true);
    let p1 = player.unwrap();
    let item = add_artifact(&mut db, "p1", 1000.0, 2);
    let (aid, aid_s) = add_announced_auction(&mut db, "l1", 104);
    s1_begin_season(&mut db, 25, 0, 100);

    let consigned = consign_auction_item(&mut db, p1, "l1", &aid_s, item, 900, 100);
    assert!(consigned.ok);
    assert_eq!(consigned.listing_fee, 20);
    db.ledger.check_escrow_invariant().expect("escrow held");

    // Bidder p2 has cash_max 400 (below reserve 900), relying on sect s2 support budget 600.
    // Then sect s2 budget shrinks to 100 BEFORE settle -> hammer = 400 + 100 = 500 < 900 -> UNSOLD!
    db.ledger.seed_balance(&Holder::Npc(p2), 400.0);
    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);

    let mut budgets = OrdMap::new();
    budgets.insert("s2".to_owned(), 100);
    let winner = Finalist {
        npc_id: "p2".to_owned(),
        sect_id: "s2".to_owned(),
        cash_max: 400,
        wtp_eff: 1000,
        passed: false,
    };
    let settled = settle_lot(
        &mut db,
        aid,
        0,
        Some(&winner),
        900,
        &mut LotSettleCtx {
            s_abs: 104,
            sect_budgets_rem: &mut budgets,
            player_id: Some(p1),
            player_present: true,
        },
    );
    assert_eq!(
        settled.status, "unsold",
        "must fail reserve re-check after sect clamp"
    );
    assert_eq!(settled.hammer, 0);
    assert_eq!(settled.trace, vec!["release_fee", "unsold_transfer"]);
    assert_eq!(db.items.get(item).unwrap().owner_id.as_deref(), Some("p1"));
    db.ledger.check_escrow_invariant().expect("escrow released");
    assert!(db.ledger_gap().abs() < 1e-5, "gap={}", db.ledger_gap());
    let _ = s1;
}

#[test]
fn per_lot_release_fee_releases_strictly_one_lot_at_a_time() {
    let (mut db, player, p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p1 = player.unwrap();
    let i_a = add_artifact(&mut db, "p1", 1000.0, 2);
    let i_b = add_artifact(&mut db, "p1", 2000.0, 3);
    let (aid, aid_s) = add_announced_auction(&mut db, "l1", 104);
    s1_begin_season(&mut db, 25, 0, 100);

    let c1 = consign_auction_item(&mut db, p1, "l1", &aid_s, i_a, 500, 100);
    let c2 = consign_auction_item(&mut db, p1, "l1", &aid_s, i_b, 800, 100);
    assert!(c1.ok && c2.ok);
    // Max 2 consigned lots enforced.
    let i_c = add_artifact(&mut db, "p1", 1000.0, 2);
    assert_eq!(
        consign_auction_item(&mut db, p1, "l1", &aid_s, i_c, 500, 100).reason,
        "consign_limit_reached"
    );

    // Settle lot 0 only -> lot 0 released, lot 1 STILL held in escrow!
    let mut budgets = OrdMap::new();
    let winner = Finalist {
        npc_id: p2.to_string(),
        sect_id: String::new(),
        cash_max: 2000,
        wtp_eff: 600,
        passed: false,
    };
    let s0 = settle_lot(
        &mut db,
        aid,
        0,
        Some(&winner),
        600,
        &mut LotSettleCtx {
            s_abs: 104,
            sect_budgets_rem: &mut budgets,
            player_id: Some(p1),
            player_present: true,
        },
    );
    assert_eq!(s0.status, "sold");
    assert_eq!(s0.trace, vec!["release_fee", "sold_transfer"]);
    assert_eq!(s0.legs.iter().sum::<i64>(), s0.hammer);
    // Lot 1 must still be in escrow (attempting to re-hold lot 1 must fail!).
    assert!(
        db.ledger
            .hold_fee(
                FeeLotKey(format!("{aid_s}:{}", c2.lot_id)),
                &Holder::Player,
                1
            )
            .is_err()
    );
    db.ledger
        .check_escrow_invariant()
        .expect("lot 1 still escrowed");

    let s1 = settle_lot(
        &mut db,
        aid,
        1,
        None,
        0,
        &mut LotSettleCtx {
            s_abs: 104,
            sect_budgets_rem: &mut budgets,
            player_id: Some(p1),
            player_present: true,
        },
    );
    assert_eq!(s1.status, "unsold");
    assert_eq!(s1.trace, vec!["release_fee", "unsold_transfer"]);
    db.ledger
        .check_escrow_invariant()
        .expect("all escrow cleared");
    assert!(db.ledger_gap().abs() < 1e-5, "gap={}", db.ledger_gap());
    db.audit().expect("audit after per-lot settle");
}

#[test]
fn s7b_never_auto_resolves_player_involved_open_auctions_and_stagger_scales() {
    assert_eq!(effective_stagger_mod(1.0), 16);
    assert_eq!(effective_stagger_mod(2.0), 8);
    assert_eq!(effective_stagger_mod(8.0), 4);

    let (mut db, player, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p1 = player.unwrap();
    let item = add_artifact(&mut db, "p1", 1000.0, 2);
    let (aid, aid_s) = add_announced_auction(&mut db, "l1", 104);
    s1_begin_season(&mut db, 25, 0, 100);
    assert!(consign_auction_item(&mut db, p1, "l1", &aid_s, item, 500, 100).ok);

    // Advance to fire_season = 104: S7b transitions announced -> open and leaves it open!
    let rep = tick_world_season(&mut db, 26, 0, 42, Some(p1), 1.0);
    assert_eq!(rep.opened, 1);
    assert_eq!(rep.settled_headless, 0);
    assert_eq!(rep.skipped_player_open, 1);
    assert_eq!(db.auctions.get(aid).unwrap().status, "open");

    // S0_auctions auto-resolves it cleanly!
    let resolved = auto_resolve_open_auctions(&mut db, Some(p1), 104);
    assert_eq!(resolved.len(), 1);
    assert_eq!(db.auctions.get(aid).unwrap().status, "settled");
    db.ledger.check_escrow_invariant().expect("escrow clean");
    assert!(db.ledger_gap().abs() < 1e-5, "gap={}", db.ledger_gap());
}

#[test]
fn detach_cleanup_and_non_player_refund_conserve_m() {
    let (mut db, player, p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p1 = player.unwrap();
    let item = add_artifact(&mut db, "p1", 1500.0, 2);
    let (_aid, aid_s) = add_announced_auction(&mut db, "l1", 104);
    s1_begin_season(&mut db, 25, 0, 100);
    let consigned = consign_auction_item(&mut db, p1, "l1", &aid_s, item, 600, 100);
    assert!(consigned.ok);

    // Place a claim-box item too.
    let claim_it = add_artifact(&mut db, "claim:l1:p1", 400.0, 2);
    let refunded = cleanup_for_detach(&mut db, p1);
    assert_eq!(refunded, consigned.listing_fee);
    assert_eq!(db.items.get(item).unwrap().owner_id.as_deref(), Some("p1"));
    assert_eq!(
        db.items.get(claim_it).unwrap().owner_id.as_deref(),
        Some("p1")
    );
    db.ledger
        .check_escrow_invariant()
        .expect("escrow released on detach");
    db.ledger.migrate_player(Some(p1), None);
    assert!(db.ledger_gap().abs() < 1e-5, "gap={}", db.ledger_gap());

    // Non-player deposit refund using stash source also keeps gap == 0.
    let before_p2 = db.ledger.balance(&Holder::Npc(p2));
    db.ledger.seed_balance(
        &Holder::Stash(MarketKey("__auction_refund_src".to_owned())),
        50.0,
    );
    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);
    let got = refund_person_deposit(&mut db, p2, 50);
    assert_eq!(got, 50);
    assert!((db.ledger.balance(&Holder::Npc(p2)) - (before_p2 + 50.0)).abs() < 1e-9);
    assert!(db.ledger_gap().abs() < 1e-5, "gap={}", db.ledger_gap());

    // Scoped deferred refund queue drains canonical `_pending_auction_refund` and legacy `_pending_auc_refund`.
    assert_eq!(PENDING_REFUND_KEY, "_pending_auction_refund");
    let before_p2_b = db.ledger.balance(&Holder::Npc(p2));
    if let Some(p2_rec) = db.people.get_mut(p2) {
        p2_rec.extras.insert(
            PENDING_REFUND_KEY.to_owned(),
            serde_json::json!([{"amount": 25, "market_sect_id": "s1", "holder_sect_id": "s1"}]),
        );
        p2_rec
            .extras
            .insert("_pending_auc_refund".to_owned(), serde_json::json!(15));
    }
    assert_eq!(reconcile_player_refunds(&mut db, p2), 40);
    assert!((db.ledger.balance(&Holder::Npc(p2)) - (before_p2_b + 40.0)).abs() < 1e-9);
    let p2_extras = &db.people.get(p2).unwrap().extras;
    assert!(!p2_extras.contains_key(PENDING_REFUND_KEY));
    assert!(!p2_extras.contains_key("_pending_auc_refund"));
    assert!(db.ledger_gap().abs() < 1e-5, "gap={}", db.ledger_gap());

    // Unfunded scoped refund stays queued under `_pending_auction_refund` without raiding other sects.
    if let Some(p2_rec) = db.people.get_mut(p2) {
        p2_rec.extras.insert(
            PENDING_REFUND_KEY.to_owned(),
            serde_json::json!([{"amount": 30, "market_sect_id": "s_missing", "holder_sect_id": "s_missing"}]),
        );
    }
    assert_eq!(reconcile_player_refunds(&mut db, p2), 0);
    assert!(
        db.people
            .get(p2)
            .unwrap()
            .extras
            .contains_key(PENDING_REFUND_KEY)
    );
    assert!(db.ledger_gap().abs() < 1e-5, "gap={}", db.ledger_gap());
}

#[test]
fn abode_density_preserved_and_barter_pavilion_great_project_roundtrip() {
    let (mut db, player, p2, _p3, _s1, l1) = make_sandbox_db(true);
    let p1 = player.unwrap();
    assert_eq!(grade_cost(1, 0), 0);
    s1_begin_season(&mut db, 50, 0, 200);
    // `l1` is a `great_seat` with no `qi.abode`; claiming it must be rejected.
    assert!(claim_abode(&mut db, p1, "l1").is_err());

    // Seed a dedicated claimable ruined abode `l2` for the density & state roundtrip.
    let l2 = PlaceId::from_u32(2).unwrap();
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Ruined Grotto".to_owned(),
            kind: Some("abode".to_owned()),
            region_id: Some("r1".to_owned()),
            province_id: Some("v1".to_owned()),
            density: Some(1.0),
            qi: Some(serde_json::json!({
                "shares": {"moc": 50.0, "tho": 50.0},
                "abode": {"state": "ruin", "grade": 2, "owner": "p99"}
            })),
            ..PlaceRecord::default()
        },
    );
    let _ = db.set_person_location(p1, Some(l2));
    set_home_array_density(db.places.get_mut(l2).unwrap(), 0.42);
    let g = claim_abode(&mut db, p1, "l2").expect("claim abode");
    assert!(g >= 1);
    assert!((home_array_density(db.places.get(l2).unwrap()) - 0.42).abs() < 1e-9);
    leave_abode(&mut db, p1, "l2");
    assert!((home_array_density(db.places.get(l2).unwrap()) - 0.42).abs() < 1e-9);
    assert_eq!(
        db.places
            .get(l2)
            .unwrap()
            .qi
            .as_ref()
            .and_then(|q| q.get("abode"))
            .and_then(|ab| ab.get("owner"))
            .and_then(serde_json::Value::as_str),
        Some("p1")
    );
    let _ = db.set_person_location(p1, Some(l1));

    // Scar mitigation via tinh_that Great Project.
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            kind: "tinh_that".to_owned(),
            stage: 2,
            standing_state: "intact".to_owned(),
            ..GreatProjectRecord::default()
        },
    );
    let before_d = db.places.get(l1).unwrap().density.unwrap();
    let push = OrdMap::new();
    assert!(scar(&mut db, "l1", -0.5, &push, 50, 0, "battle"));
    let expected_d = before_d - 0.5 * h_red(2.0, 0.40);
    assert!((db.places.get(l1).unwrap().density.unwrap() - expected_d).abs() < 1e-9);

    // Barter & Pavilion & Bulk trade keep MoneyLedger conserved.
    let p_item = add_artifact(&mut db, "p1", 1200.0, 3);
    let n_item = add_artifact(&mut db, "p2", 800.0, 2);
    let appr = appraise_barter(&db, p1, p2, &[p_item], &[n_item]);
    assert!(appr.ok);
    let bo = barter_commit(&mut db, p1, p2, &[p_item], &[n_item], 0, 0);
    assert!(bo.ok);
    assert!(pawn_item_desk(&mut db, p1, "l1", n_item, 50, 0).ok);

    let sc_it = add_artifact(&mut db, &showcase_owner("l1"), 500.0, 2);
    assert!(buy_showcase(&mut db, p1, "l1", sc_it).ok);
    assert!(bulk_buy(&mut db, p1, "l1", "herb1", 5, 10.0).ok);
    assert!(bulk_sell(&mut db, p1, "l1", "herb1", 3, 10.0).ok);
    assert!(db.ledger_gap().abs() < 1e-5, "gap={}", db.ledger_gap());
    db.audit().expect("audit after barter/pavilion/market");
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(200))]
    #[test]
    fn proptest_200_multiseason_economy_auction_conservation(
        ops in prop::collection::vec(0u8..7, 4..14),
        reserve_pct in 50i64..400,
    ) {
        let (mut db, player, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
        let p1 = player.unwrap();
        let cfg = economy_config();
        let mut year = 30i32;
        let mut season = 0u32;
        let mut active_auc: Option<(AuctionId, String, ItemId)> = None;

        for op in ops {
            let abs_s = i64::from(year) * 4 + i64::from(season);
            s1_begin_season(&mut db, year, season, abs_s);
            match op {
                0 => {
                    let _ = s6_map_prod(&mut db, season == 0, true);
                    let prov_rep = s6_provinces(&mut db, season, year, "pt");
                    let _ = s6_abode(&GameData::empty(), &mut db, "pt", abs_s);
                    let _ = s6_map_change(&mut db, year, season, "pt");
                    let _ = s7_economy(&mut db, cfg, Some(&prov_rep.econ_cache));
                    let _ = try_s7a_money(&mut db, cfg, year, season, Some(&prov_rep.econ_cache))
                        .expect("try_s7a_money");
                }
                1 => {
                    let _ = bulk_buy(&mut db, p1, "l1", "herb1", 2, 10.0);
                }
                2 => {
                    let _ = bulk_sell(&mut db, p1, "l1", "herb1", 2, 10.0);
                }
                3 => {
                    if active_auc.is_none() {
                        let (aid, aid_s) = add_announced_auction(&mut db, "l1", abs_s + 4);
                        let it = add_artifact(&mut db, "p1", 600.0, 2);
                        let res = (reserve_pct * 600 / 100).max(12);
                        if consign_auction_item(&mut db, p1, "l1", &aid_s, it, res, abs_s).ok {
                            active_auc = Some((aid, aid_s, it));
                        }
                    }
                }
                4 => {
                    if let Some((_, aid_s, it)) = active_auc.take() {
                        let _ = cancel_consignment(&mut db, p1, &aid_s, &it.to_string());
                    }
                }
                5 => {
                    let _ = tick_world_season(&mut db, year, season, 99, Some(p1), 1.0);
                    let _ = auto_resolve_open_auctions(&mut db, Some(p1), abs_s);
                    if let Some((aid, _, _)) = &active_auc
                        && db.auctions.get(*aid).is_some_and(|a| a.status == "settled" || a.status == "cancelled")
                    {
                        active_auc = None;
                    }
                }
                _ => {
                    let _ = s11_prune(&mut db, year, season, abs_s, Some(p1), &PruneConfig::default());
                }
            }
            prop_assert!(db.ledger_gap().abs() < 1e-5, "gap={}", db.ledger_gap());
            prop_assert!(db.ledger.check_escrow_invariant().is_ok());
            prop_assert!(db.audit().is_ok());
            season += 1;
            if season >= 4 {
                season = 0;
                year += 1;
            }
        }
        // Clean up any leftover announced auction and verify escrow cleared.
        if let Some((_, aid_s, _)) = active_auc {
            let _ = sim_world::auctions::cancel_auction(&mut db, &aid_s, "end");
            prop_assert!(db.ledger.check_escrow_invariant().is_ok());
            prop_assert!(db.ledger_gap().abs() < 1e-5);
        }
    }
}
