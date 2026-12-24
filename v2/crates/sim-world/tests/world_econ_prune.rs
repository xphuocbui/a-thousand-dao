//! Wave 3a Lane 3A-1 verification suite:
//! - 200-case proptest on multi-season economy/auction/consignment conservation
//! - Mutation Bug #5 (`64b8fa496`) reserve re-check at settle
//! - Strict per-lot `release_fee` ordering (never bulk at auction start)
//! - Stage 4b `burn_craft` ordering & `pool_reserve_floors = 2.06`
//! - Stage 6 treasury invest formula `max(0, Tr - R) * inv_frac`
//! - Non-player detach edge case (`cleanup_for_detach` & `refund_person_deposit`)
//! - `S7b_auctions` never auto-resolves player-involved open auctions
//! - Winter vs Spring compaction guard (Winter defers non-cast dead strangers to Spring)
//! - Real Y200 `S1`/`S2_spring`/`S6`/`S7`/`S7b`/`S11` smoke test.

use std::io::Read;
use std::path::PathBuf;

use proptest::prelude::*;
use serde_json::json;
use sim_core::{
    AuctionId, EventId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId,
};
use sim_data::{
    AuctionRecord, EventFlagRecord, EventFollowupRecord, EventRecord, GameData, GreatProjectRecord,
    ItemRecord, MarketRecord, PersonRecord, PlaceRecord, ProvinceRecord, RegionRecord, SectRecord,
    StandingRecord,
};
use sim_state::{FeeLotKey, Holder, MarketKey, WorldDb, import_godot_json_save};
use sim_world::TickCtx;
use sim_world::auctions::{
    Finalist, LotSettleCtx, auto_resolve_open_auctions, cancel_consignment, cleanup_for_detach,
    consign_auction_item, effective_stagger_mod, refund_person_deposit, settle_lot,
    tick_world_season,
};
use sim_world::economy::{
    DEFAULT_POOL_RESERVE_SEASONS, appraise_barter, barter_commit, bulk_buy, bulk_sell,
    buy_showcase, economy_config, pawn_item_desk, s1_begin_season, s7_economy, s7a_money,
    showcase_owner,
};
use sim_world::provinces::{
    claim_abode, grade_cost, h_red, home_array_density, leave_abode, s2_spring, s6_abode,
    s6_map_change, s6_map_prod, s6_provinces, scar, set_home_array_density,
};
use sim_world::pruning::{PruneConfig, s11_prune};

fn must_parse<T: std::str::FromStr>(raw: &str) -> T {
    raw.parse().unwrap_or_else(|_| unreachable!())
}

fn id_or_min<T: sim_core::IdKey>(raw: u32) -> T {
    T::from_raw(raw).unwrap_or_else(|| T::from_raw(1).unwrap_or_else(|| unreachable!()))
}

fn make_sandbox_db(
    with_player: bool,
) -> (
    WorldDb,
    Option<PersonId>,
    PersonId,
    PersonId,
    SectId,
    PlaceId,
) {
    let mut db = WorldDb::new();
    let r1: RegionId = must_parse("r1");
    let s1: SectId = must_parse("s1");
    let s2: SectId = must_parse("s2");
    let l1: PlaceId = id_or_min(1);
    let v1: ProvinceId = id_or_min(1);
    let p1: PersonId = must_parse("p1");
    let p2: PersonId = must_parse("p2");
    let p3: PersonId = must_parse("p3");

    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Central".to_owned(),
            holder: Some(json!("s1")),
            places: vec!["l1".to_owned()],
            price_index: Some(json!({"herb":1.0,"ore":1.0,"beast":1.0,"special":1.0,"pill":1.0})),
            ..RegionRecord::default()
        },
    );
    db.provinces.insert_with_id(
        v1,
        ProvinceRecord {
            id: "v1".to_owned(),
            key: "prov_1".to_owned(),
            name: "Central Prov".to_owned(),
            region_id: "r1".to_owned(),
            kind: Some("settlement".to_owned()),
            seat_kind: Some("great_seat".to_owned()),
            seat_place: Some("l1".to_owned()),
            population: Some(100.0),
            p0: Some(json!({"population":100.0})),
            own_value: Some(json!({"ngung_khi_thao":200.0})),
            ..ProvinceRecord::default()
        },
    );
    db.places.insert_with_id(l1, PlaceRecord {
        id: "l1".to_owned(), name: "Grand Market".to_owned(), kind: Some("great_seat".to_owned()),
        region_id: Some("r1".to_owned()), province_id: Some("v1".to_owned()),
        holder: Some(json!("s1")), market: Some(true), density: Some(1.4),
        qi: Some(json!({"shares":{"moc":50.0,"tho":50.0}})),
        site: Some(json!({"kind":"linh_thach","base_output":2000.0,"reserve":50000.0,"reserve_max":50000.0,"worked":true,"last_output":2000.0})),
        ..PlaceRecord::default()
    });
    for (id, sid, name, hq, leader, lv) in [
        (s1, "s1", "Jade Peak", Some("l1"), Some("p2"), 4i64),
        (s2, "s2", "Iron Ridge", None, None, 2),
    ] {
        db.upsert_sect(
            id,
            SectRecord {
                id: sid.to_owned(),
                key: format!("sect_{sid}"),
                name: name.to_owned(),
                kind: Some("great".to_owned()),
                status: Some("active".to_owned()),
                hq_place_id: hq.map(str::to_owned),
                leader_id: leader.map(str::to_owned),
                levels: Some(json!({"holdings": lv, "trade": lv})),
                dials: Some(json!({"tax": 2, "openness": 2})),
                ..SectRecord::default()
            },
        );
    }
    for (id, pid, name, player, realm, sect, att) in [
        (
            p1,
            "p1",
            "Hero",
            with_player,
            2i64,
            (!with_player).then_some("s1"),
            None,
        ),
        (p2, "p2", "Elder A", false, 2, Some("s1"), Some(40i64)),
        (p3, "p3", "Loose Hermit", false, 1, None, None),
    ] {
        db.upsert_person(
            id,
            PersonRecord {
                id: pid.to_owned(),
                name: name.to_owned(),
                alive: true,
                is_player: player,
                realm_index: realm,
                location_id: Some("l1".to_owned()),
                sect_id: sect.map(str::to_owned),
                attitude: att.map(|a| json!(a)),
                ..PersonRecord::default()
            },
        );
    }
    let mut m_fields = OrdMap::new();
    for (k, v) in [
        ("id", json!("mk:s1")),
        ("sect_id", json!("s1")),
        ("regions", json!(["r1"])),
        ("pool_start_of_season", json!(50_000.0)),
        ("turnover_player", json!(0.0)),
        (
            "classes",
            json!({"herb1":{"kind":"herb","p":1.0,"bs":100.0,"s":150.0,"d_scale":1.0},"ore1":{"kind":"ore","p":1.0,"bs":100.0,"s":150.0,"d_scale":1.0}}),
        ),
        (
            "crafted",
            json!({"pill1":{"kind":"pill","out":200.0,"ps_at":0.8},"artifact2":{"kind":"artifact","out":100.0,"ps_at":0.8},"talisman1":{"kind":"talisman","out":150.0,"ps_at":0.8}}),
        ),
    ] {
        m_fields.insert(k.to_owned(), v);
    }
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: m_fields,
        },
    );

    db.ledger.set_player_id_raw(with_player.then_some(p1));
    let p1_holder = if with_player {
        Holder::Player
    } else {
        Holder::Npc(p1)
    };
    db.ledger.seed_balance(&p1_holder, 5_000.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 3_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 800.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 80_000.0);
    db.ledger.seed_balance(&Holder::Sect(s2), 50_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 60_000.0);
    db.ledger
        .seed_balance(&Holder::Stash(MarketKey("s1".to_owned())), 5_000.0);
    db.next_ids.insert("items".to_owned(), 100);
    db.next_ids.insert("auctions".to_owned(), 10);
    db.next_ids.insert("events".to_owned(), 10);
    let _ = db.audit();
    (db, with_player.then_some(p1), p2, p3, s1, l1)
}

fn add_artifact(db: &mut WorldDb, owner: &str, value: f64, grade: i64) -> ItemId {
    let raw = db.alloc_id("items");
    let iid: ItemId = id_or_min(raw);
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(owner.to_owned()),
            kind: Some("artifact".to_owned()),
            name: Some(format!("Blade #{raw}")),
            tier: Some(2),
            grade: Some(grade),
            value: Some(value),
            v_q0: Some(value),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    iid
}

fn add_announced_auction(
    db: &mut WorldDb,
    place_id: &str,
    fire_season: i64,
) -> (AuctionId, String) {
    let raw = db.alloc_id("auctions");
    let aid: AuctionId = id_or_min(raw);
    let aid_s = format!("c{raw}");
    db.upsert_auction(
        aid,
        AuctionRecord {
            id: aid_s.clone(),
            year: fire_season / 4,
            season: fire_season % 4,
            status: "announced".to_owned(),
            announce_season: fire_season - 4,
            fire_season,
            place_id: place_id.to_owned(),
            place_kind: "great_seat".to_owned(),
            place_name: "Grand Market".to_owned(),
            region_id: "r1".to_owned(),
            market_sect_id: "s1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            is_great_seat: true,
            grand_venue_id: -1,
            ..AuctionRecord::default()
        },
    );
    (aid, aid_s)
}

#[test]
fn stage_4b_burn_craft_ordering_and_pool_reserve_floor() {
    let (mut db, _player, _p2, _p3, s1, _l1) = make_sandbox_db(true);
    let s2: SectId = must_parse("s2");
    let cfg = economy_config();
    s1_begin_season(&mut db, 100, 0, 400);
    let rep = s7a_money(&mut db, cfg, 100, 0, None);
    assert_eq!(
        rep.stage_trace,
        vec![
            "mines",
            "stipends",
            "commons_missions",
            "baskets_stones",
            "workshop_fuel_burn_craft",
            "market_income",
            "treasury_invest",
        ]
    );
    assert!(rep.workshop_fuel.alchemy > 0.0);
    assert!(rep.workshop_fuel.artifact > 0.0);
    assert!(rep.workshop_fuel.talisman > 0.0);
    // Verify Stage 6 treasury invest: max(0, Tr - R) * inv_frac, R = (1 + reserve_mult) * (stipends + cash_costs).
    let s2_inv_v = 50_000.0 * cfg.money.inv_frac;
    let s2_invest = s2_inv_v * (1.0 - cfg.money.inv_miss) * (1.0 - cfg.demand.goods_frac);
    assert!((50_000.0 - db.ledger.balance(&Holder::Sect(s2)) - s2_invest).abs() < 1e-6);
    let s1_invest = rep.invest - s2_invest;
    let s1_tr_pre = db.ledger.balance(&Holder::Sect(s1)) + s1_invest;
    let s1_costs = db
        .sects
        .get(s1)
        .and_then(|s| s.cash_costs.as_ref())
        .and_then(|v| v.as_f64())
        .unwrap_or(0.0);
    let s1_r = (1.0 + cfg.money.reserve_mult) * (rep.stipends + s1_costs);
    let s1_inv_v = (s1_tr_pre - s1_r).max(0.0) * cfg.money.inv_frac;
    let s1_miss =
        (s1_inv_v * cfg.money.inv_miss).min(cfg.money.mission_base * cfg.money.mission_scale[2]);
    let s1_expected =
        s1_miss + s1_inv_v * (1.0 - cfg.money.inv_miss) * (1.0 - cfg.demand.goods_frac);
    assert!(
        (s1_invest - s1_expected).abs() < 1e-6,
        "s1_invest={s1_invest} expected={s1_expected}"
    );
    let floor = db.ledger.pool_reserve_floor(&MarketKey("s1".to_owned()));
    assert!(floor > 0.0);
    assert!((DEFAULT_POOL_RESERVE_SEASONS - 2.06).abs() < 1e-12);
    assert!(db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned()))) + 1e-6 >= floor);
    assert!(db.ledger_gap().abs() < 1e-5, "gap={}", db.ledger_gap());
    db.audit().expect("audit after S7a");
}

#[test]
fn stage_4b_respects_locked_order_alchemy_then_artifact_then_talisman() {
    let (mut db, _player, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let cfg = economy_config();
    // Set pool so only alchemy + partial artifact can burn above floor.
    let m_sects = vec![("mk:s1".to_owned(), "s1".to_owned(), vec!["r1".to_owned()])];
    let mut floors = OrdMap::new();
    floors.insert("s1".to_owned(), 59_950.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 60_000.0);
    let wf = sim_world::economy::world_money::run_workshop_fuel(
        &mut db,
        cfg,
        sim_world::economy::craft_fuel_rates(),
        &m_sects,
        &floors,
    );
    assert!((wf.alchemy - (0.05 * 200.0 / 0.8)).abs() < 1e-9);
    assert!(wf.artifact > 0.0 && wf.artifact < (0.85 * 100.0 / 0.8));
    assert_eq!(
        wf.talisman, 0.0,
        "talisman must not burn once spendable exhausted"
    );
    assert!((wf.total - 50.0).abs() < 1e-9);
}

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
}

#[test]
fn winter_pruning_defers_non_cast_dead_strangers_to_spring() {
    let (mut db, player, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p_stranger = PersonId::from_u32(50).unwrap();
    let p_cast = PersonId::from_u32(51).unwrap();
    db.upsert_person(
        p_stranger,
        PersonRecord {
            id: "p50".to_owned(),
            name: "Wanderer".to_owned(),
            alive: false,
            death_year: Some(100),
            memories: vec![json!({"yr": 99, "s": 0, "kind": "met"})],
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p_cast,
        PersonRecord {
            id: "p51".to_owned(),
            name: "Legend".to_owned(),
            alive: false,
            death_year: Some(100),
            cast_key: Some("legend_51".to_owned()),
            memories: (0..12)
                .map(|i| json!({"yr": 80 + i, "s": 0, "kind": "feat"}))
                .collect(),
            ..PersonRecord::default()
        },
    );
    let old_auc = AuctionId::from_u32(2).unwrap();
    db.upsert_auction(
        old_auc,
        AuctionRecord {
            id: "c2".to_owned(),
            status: "settled".to_owned(),
            fire_season: 10,
            settled_season: Some(10),
            place_id: "l1".to_owned(),
            ..AuctionRecord::default()
        },
    );

    let cfg = PruneConfig::default();
    // Run Winter (3) FIRST: p51 gets cast_compacted = true; p50 MUST be deferred!
    let w_rep = s11_prune(&mut db, 200, 3, 803, player, &cfg);
    assert_eq!(w_rep.compacted_cast, 1);
    assert_eq!(w_rep.pruned_auctions, 1);
    assert_eq!(db.people.get(p_cast).unwrap().cast_compacted, Some(true));
    assert_eq!(db.people.get(p_cast).unwrap().memories.len(), 8);
    assert_eq!(db.people.get(p_stranger).unwrap().cast_compacted, None);
    assert_eq!(db.people.get(p_stranger).unwrap().compacted, None);

    // Run Spring (0): p50 gets stubbed to compacted = true!
    db.upsert_event(
        EventId::from_u32(1).unwrap(),
        EventRecord {
            id: "e1".to_owned(),
            year: 100,
            season: 0,
            event_type: Some("npc_agency".to_owned()),
            news: Some(false),
            ..EventRecord::default()
        },
    );
    let sp_rep = s11_prune(&mut db, 201, 0, 804, player, &cfg);
    assert_eq!(sp_rep.compacted_strangers, 1);
    assert_eq!(sp_rep.pruned_events, 1);
    assert!(sp_rep.watch_retained_recorded);
    assert_eq!(db.people.get(p_stranger).unwrap().compacted, Some(true));
    assert_eq!(db.people.get(p_stranger).unwrap().cast_compacted, None);

    // Summer (1): expired flag + dead followup + dead standing cleanup.
    db.event_store.set_flag(EventFlagRecord {
        id: "flag:old".to_owned(),
        kind: "flag".to_owned(),
        expires_season: Some(500),
        ..EventFlagRecord::default()
    });
    db.event_store.set_followup(EventFollowupRecord {
        id: "u1".to_owned(),
        root_id: "p50".to_owned(),
        due_season: 900,
        ..EventFollowupRecord::default()
    });
    db.standing.insert(
        "s1:p50".to_owned(),
        StandingRecord {
            id: "s1:p50".to_owned(),
            sect: "s1".to_owned(),
            person: "p50".to_owned(),
            ..StandingRecord::default()
        },
    );
    let su_rep = s11_prune(&mut db, 201, 1, 805, player, &cfg);
    assert!(su_rep.pruned_event_state >= 3);

    // Autumn (2): living NPC clutter compaction (realm <= 1 keeps 0 mundane unequipped items).
    let _clutter1 = add_artifact(&mut db, "p3", 50.0, 1);
    let _clutter2 = add_artifact(&mut db, "p3", 60.0, 1);
    let au_rep = s11_prune(&mut db, 201, 2, 806, player, &cfg);
    assert_eq!(au_rep.clutter_removed, 2);
    db.audit().expect("audit after 4-season prune");
}

#[test]
fn abode_density_preserved_and_barter_pavilion_great_project_roundtrip() {
    let (mut db, player, p2, _p3, _s1, l1) = make_sandbox_db(true);
    let p1 = player.unwrap();
    assert_eq!(grade_cost(1, 0), 0);
    set_home_array_density(db.places.get_mut(l1).unwrap(), 0.42);
    s1_begin_season(&mut db, 50, 0, 200);
    let g = claim_abode(&mut db, p1, "l1").expect("claim abode");
    assert!(g >= 1);
    assert!((home_array_density(db.places.get(l1).unwrap()) - 0.42).abs() < 1e-9);
    leave_abode(&mut db, p1, "l1");
    assert!((home_array_density(db.places.get(l1).unwrap()) - 0.42).abs() < 1e-9);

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
    let p_item = add_artifact(&mut db, "p1", 1000.0, 2);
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
                    let _ = s7a_money(&mut db, cfg, year, season, Some(&prov_rep.econ_cache));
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

#[test]
fn real_y200_smoke_s1_s6_s7_s11() {
    let fixture = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut bytes = Vec::new();
    std::fs::File::open(fixture)
        .expect("open y200 fixture")
        .read_to_end(&mut bytes)
        .expect("read y200 fixture");
    let imported = import_godot_json_save(&bytes).expect("import y200");
    let mut db = imported.db;
    let player_id: Option<PersonId> = imported.session.player_id.parse().ok();
    let gd = GameData::empty();
    let cfg = economy_config();
    let mut rng = GodotPcg32::from_seed(11);
    let mut ctx = TickCtx {
        year: 200,
        season: 0,
        abs_season: 800,
        seed: 11,
        player_id,
        observer_only: false,
        news: Vec::new(),
    };

    s1_begin_season(&mut db, ctx.year, ctx.season, ctx.abs_season);
    let _ = s2_spring(&gd, &mut db, &mut rng, &mut ctx);
    let _ = s6_map_prod(&mut db, true, true);
    let prov_rep = s6_provinces(&mut db, 0, 200, "11");
    let _ = s6_abode(&gd, &mut db, "11", ctx.abs_season);
    let _ = s6_map_change(&mut db, 200, 0, "11");
    let _ = s7_economy(&mut db, cfg, Some(&prov_rep.econ_cache));
    let m_rep = s7a_money(&mut db, cfg, 200, 0, Some(&prov_rep.econ_cache));
    assert!(m_rep.mines > 0.0);
    assert_eq!(m_rep.stage_trace.len(), 7);
    let _ = tick_world_season(&mut db, 200, 0, 11, player_id, 1.0);
    for s in 0u32..4 {
        let _ = s11_prune(
            &mut db,
            200,
            s,
            800 + i64::from(s),
            player_id,
            &PruneConfig::default(),
        );
    }
    assert!(db.ledger_gap().abs() < 1e-5, "y200 gap={}", db.ledger_gap());
    db.ledger
        .check_escrow_invariant()
        .expect("y200 escrow invariant");
    db.audit()
        .expect("y200 audit after full S1/S2/S6/S7/S11 smoke");
}
