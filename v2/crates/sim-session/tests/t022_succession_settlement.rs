//! `T-022` (`RC-003`, `RC24-018`, `RC24-136`) Rust succession settlement regression suite:
//! 1. Read-only preflight rejecting invalid / dead / beast / self heirs with zero partial mutation.
//! 2. No-market estate tax burn via `MoneyCause::Custom("estate_tax")` (zero phantom Stash) +
//!    200-case randomized Formula-H conservation property test.
//! 3. Pre-loss `priority_item_ids` heirloom prioritization preserving breakthrough/tier/bound rules.
//! 4. Real Gen 2+ `fresh_bonus` crediting matching `SuccessionDetailView.fresh_karma_breakdown`,
//!    with lineage GP exclusion, deduplication, and `cap_per_life` enforcement.
//! 5. Fixed-world common geography & Codex knowledge carryover, per-life `extras`/`last_death`/
//!    `heir_baselines` hygiene, Natal Treasure tenure materialization, and `known_killer` parity.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, ViewReq, WireRequest};
use sim_core::{GodotPcg32, IdKey, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, ItemRecord, MarketRecord, PersonRecord,
    PlaceRecord, QuestRecord, RegionRecord, SectRecord, TieRecord,
};
use sim_session::SimHost;
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::succession::{
    DEFAULT_HEIRLOOM_MAX, settle_heir_estate_ex, try_settle_heir_estate_ex,
    try_settle_heir_estate_with_priorities,
};

fn shared_gd() -> Arc<GameData> {
    static GD: OnceLock<Arc<GameData>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).unwrap_or_default())
    })
    .clone()
}

fn post_cmd(host: &mut SimHost, command: Command) -> Reply {
    let raw = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })
    .unwrap_or_else(|e| unreachable!("encode cmd: {e}"));
    serde_json::from_slice(&host.post(&raw)).unwrap_or_else(|e| unreachable!("decode reply: {e}"))
}

fn post_view(host: &mut SimHost, view: ViewReq) -> Reply {
    let raw = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    })
    .unwrap_or_else(|e| unreachable!("encode view: {e}"));
    serde_json::from_slice(&host.post(&raw)).unwrap_or_else(|e| unreachable!("decode reply: {e}"))
}

fn pid(n: u32) -> PersonId {
    PersonId::from_raw(n).unwrap_or_else(|| unreachable!("pid"))
}

fn iid(n: u32) -> ItemId {
    ItemId::from_raw(n).unwrap_or_else(|| unreachable!("iid"))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::from_raw(n).unwrap_or_else(|| unreachable!("lid"))
}

fn rid(n: u32) -> RegionId {
    RegionId::from_raw(n).unwrap_or_else(|| unreachable!("rid"))
}

fn sid(n: u32) -> SectId {
    SectId::from_raw(n).unwrap_or_else(|| unreachable!("sid"))
}

fn make_estate_db(
    with_market: bool,
    old_purse: f64,
    heir_purse: f64,
    heir_realm: i64,
    attached_old: bool,
) -> (WorldDb, PersonId, PersonId, PersonId, PersonId) {
    let mut db = WorldDb::new();
    let r1 = rid(1);
    let l1 = lid(1);
    let old_pid = pid(1);
    let heir_pid = pid(2);
    let dead_pid = pid(3);
    let beast_pid = pid(4);

    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            ..RegionRecord::default()
        },
    );
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Cloud City".to_owned(),
            kind: Some("city".to_owned()),
            region_id: Some("r1".to_owned()),
            sect_id: with_market.then(|| "s1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    if with_market {
        let s1 = sid(1);
        db.sects.insert_with_id(
            s1,
            SectRecord {
                id: "s1".to_owned(),
                status: Some("active".to_owned()),
                ..SectRecord::default()
            },
        );
        let mut mf = OrdMap::new();
        mf.insert("id".to_owned(), json!("mk:s1"));
        mf.insert("sect_id".to_owned(), json!("s1"));
        mf.insert("regions".to_owned(), json!({"r1": {"acc": 1.0}}));
        db.markets.insert(
            "mk:s1".to_owned(),
            MarketRecord {
                id: "mk:s1".to_owned(),
                fields: mf,
            },
        );
    }

    db.upsert_person(
        old_pid,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Elder Ancestor".to_owned(),
            alive: false,
            is_player: attached_old,
            realm_index: 3,
            location_id: Some("l1".to_owned()),
            equipped: Some(json!({"weapon": "i10"})),
            beasts: vec![json!("p4")],
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        heir_pid,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Living Heir".to_owned(),
            alive: true,
            is_player: false,
            realm_index: heir_realm,
            location_id: Some("l1".to_owned()),
            parent_id: Some("p1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        dead_pid,
        PersonRecord {
            id: "p3".to_owned(),
            name: "Fallen Disciple".to_owned(),
            alive: false,
            is_player: false,
            realm_index: 1,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        beast_pid,
        PersonRecord {
            id: "p4".to_owned(),
            name: "Spirit Fox".to_owned(),
            alive: true,
            is_beast: true,
            realm_index: 1,
            owner_id: Some("p1".to_owned()),
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_item(
        iid(10),
        ItemRecord {
            id: "i10".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            named: Some("cloud_blade".to_owned()),
            rarity: Some(4),
            value: Some(1_200.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );

    if attached_old {
        db.ledger.set_player_id_raw(Some(old_pid));
        db.ledger.seed_balance(&Holder::Player, old_purse);
    } else {
        db.ledger.set_player_id_raw(None);
        db.ledger.seed_balance(&Holder::Npc(old_pid), old_purse);
    }
    db.ledger.seed_balance(&Holder::Npc(heir_pid), heir_purse);
    if with_market {
        db.ledger
            .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 5_000.0);
    }
    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);
    (db, old_pid, heir_pid, dead_pid, beast_pid)
}

#[test]
fn t022_preflight_rejects_invalid_heir_with_zero_partial_mutation() {
    let (mut db, old_pid, _heir_pid, dead_pid, beast_pid) =
        make_estate_db(false, 2_500.0, 40.0, 1, true);
    let before = serde_json::to_value(&db).expect("snap before");
    let missing_pid = pid(999);

    for (label, from_id, to_id) in [
        ("dead heir", old_pid, dead_pid),
        ("beast heir", old_pid, beast_pid),
        ("missing heir", old_pid, missing_pid),
        ("self heir", old_pid, old_pid),
        ("missing predecessor", missing_pid, pid(2)),
    ] {
        let err = try_settle_heir_estate_with_priorities(&mut db, from_id, to_id, false, &[])
            .expect_err(&format!("{label} must fail preflight"));
        assert!(!err.to_string().is_empty(), "{label}: empty error");
        assert_eq!(
            serde_json::to_value(&db).expect("snap after"),
            before,
            "{label}: preflight failure must leave WorldDb bit-for-bit untouched"
        );
        let legacy = settle_heir_estate_ex(&mut db, from_id, to_id, false);
        assert!(
            legacy.switch_error.is_some(),
            "{label}: legacy wrapper must surface switch_error"
        );
        assert_eq!(
            serde_json::to_value(&db).expect("snap after legacy"),
            before,
            "{label}: legacy wrapper must leave WorldDb bit-for-bit untouched"
        );
    }
    db.audit().expect("WorldDb audit clean");
}

#[test]
fn t022_no_market_estate_tax_burns_cleanly_with_200_case_formula_h_proptest() {
    // 1. Direct deterministic no-market check: zero phantom Stash("estate_tax") + exact burn book.
    let (mut db, old_pid, heir_pid, _, _) = make_estate_db(false, 5_000.75, 80.50, 0, true);
    let out = try_settle_heir_estate_ex(&mut db, old_pid, heir_pid, false)
        .expect("no-market estate settlement must succeed");
    assert_eq!(
        out.heir_purse_received, 200.0,
        "R0 heir purse cap is 200 LT"
    );
    assert!(
        (out.taxed_to_sink - 4_800.75).abs() < 1e-9,
        "taxed_to_sink must equal 4800.0 tax + 0.75 frac, got {}",
        out.taxed_to_sink
    );
    assert!(
        !db.ledger
            .stash_keys()
            .contains(&MarketKey("estate_tax".to_owned())),
        "no-market estate tax must NEVER create phantom Holder::Stash(estate_tax)"
    );
    assert_eq!(
        db.ledger
            .balance(&Holder::Stash(MarketKey("estate_tax".to_owned()))),
        0.0
    );
    let ledger_json = serde_json::to_value(&db.ledger).expect("ledger json");
    let burned_tax = ledger_json
        .get("burned")
        .and_then(|b| b.get("estate_tax"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    assert!(
        (burned_tax - 4_800.0).abs() < 1e-9,
        "no-market estate tax must burn via MoneyCause::Custom(\"estate_tax\"), got {burned_tax}"
    );
    assert!(db.ledger_gap().abs() < 1e-5, "gap={}", db.ledger_gap());
    assert_eq!(db.ledger.balance(&Holder::Npc(old_pid)), 0.0);
    let heir_bal = db.ledger.balance(&Holder::Player);
    assert!((heir_bal - heir_bal.floor()).abs() < 1e-9);
    db.audit().expect("audit clean");

    // 2. 200-case randomized property test across market/no-market, attached/detached, all realms,
    //    and whole+fractional purses (`property-test-conservation-fixes.md`).
    let mut rng = GodotPcg32::from_seed(0x0022_E57A_C0DE);
    for case in 0..200_usize {
        let with_market = case % 3 == 0;
        let attached_old = case % 4 != 3;
        let heir_realm = i64::from(rng.randi_range(0, 4));
        let old_purse =
            f64::from(rng.randi_range(0, 400_000)) + f64::from(rng.randi_range(0, 99)) / 100.0;
        let heir_purse =
            f64::from(rng.randi_range(0, 20_000)) + f64::from(rng.randi_range(0, 99)) / 100.0;
        let (mut rdb, op, hp, _, _) =
            make_estate_db(with_market, old_purse, heir_purse, heir_realm, attached_old);
        let res = try_settle_heir_estate_ex(&mut rdb, op, hp, false)
            .unwrap_or_else(|e| panic!("case {case} failed: {e}"));
        assert_eq!(rdb.ledger.player_id(), Some(hp), "case {case}");
        assert!(
            rdb.ledger.balance(&Holder::Npc(op)).abs() < 1e-9,
            "case {case}: dead predecessor balance must be 0"
        );
        let pb = rdb.ledger.balance(&Holder::Player);
        assert!(
            (pb - pb.floor()).abs() < 1e-9,
            "case {case}: promoted player must hold whole stones, got {pb}"
        );
        assert!(
            rdb.ledger_gap().abs() < 1e-5,
            "case {case}: Formula H violated, gap={}",
            rdb.ledger_gap()
        );
        assert!(
            !rdb.ledger
                .stash_keys()
                .contains(&MarketKey("estate_tax".to_owned())),
            "case {case}: phantom Stash(estate_tax) must never be created"
        );
        let expected_drain = old_purse;
        let actual_drain = res.heir_purse_received + res.taxed_to_sink;
        assert!(
            (actual_drain - expected_drain).abs() < 1e-4,
            "case {case}: drain mismatch expected={expected_drain} actual={actual_drain}"
        );
        rdb.audit()
            .unwrap_or_else(|e| panic!("case {case}: audit failed: {e}"));
    }
}

#[test]
fn t022_priority_item_ids_transfer_pre_loss_and_preserve_exclusions() {
    let gd = shared_gd();
    let (mut db, old_pid, heir_pid, _, _) = make_estate_db(true, 1_000.0, 20.0, 0, true);
    // Add 3 more named artifacts (4 total named artifacts: i10, i11, i12, i13).
    for n in 11_u32..=13 {
        db.upsert_item(
            iid(n),
            ItemRecord {
                id: format!("i{n}"),
                owner_id: Some("p1".to_owned()),
                kind: Some("artifact".to_owned()),
                named: Some(format!("relic_{n}")),
                rarity: Some(4),
                tier: Some(2),
                value: Some(900.0),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
    }
    // Add 6 ordinary misc items (i20..i25); pin low-rarity i24 and i25 + named i13.
    for n in 20_u32..=25 {
        db.upsert_item(
            iid(n),
            ItemRecord {
                id: format!("i{n}"),
                owner_id: Some("p1".to_owned()),
                kind: Some("material".to_owned()),
                rarity: Some(if n >= 24 { 1 } else { 4 }),
                value: Some(if n >= 24 { 5.0 } else { 500.0 }),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
    }
    // Add forbidden items that MUST stay excluded even if submitted in `priority_item_ids`.
    db.upsert_item(
        iid(30),
        ItemRecord {
            id: "i30".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("pill".to_owned()),
            template_id: Some("truc_co_dan".to_owned()),
            rarity: Some(3),
            value: Some(400.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        iid(31),
        ItemRecord {
            id: "i31".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("cong_phap".to_owned()),
            tier: Some(3), // heir_realm = 0 -> tier > 0 + 1 excluded
            rarity: Some(4),
            value: Some(800.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        iid(32),
        ItemRecord {
            id: "i32".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            bound: Some(true),
            rarity: Some(5),
            value: Some(2_000.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );

    let mut host = SimHost::new(2201);
    host.attach_game_data(gd);
    host.install_world_state(1200, 0, 2201, 1, db, false);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().life_over = true;
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "succession".to_owned();
    host.session_mut().karma = 5;

    let rep = post_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: Some("p2".to_owned()),
            inherit_abode: Some(false),
            reattune_abode: Some(false),
            priority_item_ids: Some(vec![
                "i30".to_owned(),
                "i31".to_owned(),
                "i32".to_owned(),
                "i24".to_owned(),
                "i25".to_owned(),
                "i13".to_owned(),
            ]),
            extra_perks: Some(0),
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    );
    assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");
    let _ = (old_pid, heir_pid);

    // All 3 eligible pinned items (`i24`, `i25`, `i13`) transferred pre-loss to `p2`!
    for id_num in [24_u32, 25, 13] {
        let it = host.db().items.get(iid(id_num)).expect("pinned item");
        assert_eq!(
            it.owner_id.as_deref(),
            Some("p2"),
            "pinned item i{id_num} must transfer pre-loss to heir p2"
        );
        assert_ne!(
            it.lost,
            Some(true),
            "pinned item i{id_num} must not be marked lost"
        );
    }
    // Unpinned named artifacts (`i10`, `i11`, `i12`) were displaced by the 3 pinned heirlooms
    // and properly disposed as `lost = true` at the death place.
    for id_num in [10_u32, 11, 12] {
        let it = host.db().items.get(iid(id_num)).expect("displaced relic");
        assert_ne!(it.owner_id.as_deref(), Some("p2"));
        assert_eq!(it.lost, Some(true));
    }
    // Excluded items (`i30` breakthrough pill, `i31` over-tier manual, `i32` bound relic) stayed excluded!
    for id_num in [30_u32, 31, 32] {
        let it = host.db().items.get(iid(id_num)).expect("excluded item");
        assert_ne!(
            it.owner_id.as_deref(),
            Some("p2"),
            "excluded item i{id_num} must NEVER transfer via priority_item_ids"
        );
    }
    assert_eq!(
        host.session()
            .heir_baselines
            .get("heirlooms_count")
            .and_then(Value::as_u64),
        Some(DEFAULT_HEIRLOOM_MAX as u64)
    );
}

#[test]
fn t022_fresh_bonus_credits_real_gen2_milestones_matches_view_and_deduplicates() {
    let gd = shared_gd();
    let (mut db, _, _, _, _) = make_estate_db(true, 500.0, 50.0, 0, true);
    let p1 = pid(1);
    let max_lvl = sim_rules::cultivation::ladder::level_cap(&gd);
    // Gen 2 heir life starting at NA (realm 3) stage 0, climbed to NA stage 2 (same realm -> 0 realm_karma).
    if let Some(p) = db.people.get_mut(p1) {
        p.alive = true;
        p.is_player = true;
        p.realm_index = 4;
        p.stage = 2;
        p.level = max_lvl;
        p.level_peak = max_lvl;
        p.birth_mode = Some("thien_dinh".to_owned());
        p.extras
            .insert("dao_stele_karma_boons".to_owned(), json!(1));
    }
    // Add completed Great Project (`dan_lo` max_stages = 3) where p1 is fresh patron (not inherited).
    db.great_projects.insert(
        "gp_l1".to_owned(),
        GreatProjectRecord {
            id: "gp_l1".to_owned(),
            place_id: "l1".to_owned(),
            kind: "dan_lo".to_owned(),
            stage: 3,
            damaged_stage: 0,
            standing_state: "intact".to_owned(),
            patron_ids: Some(json!({"p1": true})),
            ..GreatProjectRecord::default()
        },
    );
    // Add completed Major + Legendary quests by p1 using exact live `status`/`kind` schema.
    for (qid, kind) in [("q_maj_1", "major"), ("q_leg_1", "legendary")] {
        let mut fields = OrdMap::new();
        fields.insert("player_id".to_owned(), json!("p1"));
        fields.insert("status".to_owned(), json!("completed"));
        fields.insert("kind".to_owned(), json!(kind));
        db.quests.insert(
            qid.to_owned(),
            QuestRecord {
                id: qid.to_owned(),
                fields,
            },
        );
    }

    let mut host = SimHost::new(2202);
    host.attach_game_data(Arc::clone(&gd));
    host.install_world_state(1250, 0, 2202, 1, db, false);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    host.session_mut().continue_generation = 2;
    host.session_mut().is_heir_life = true;
    host.session_mut().start_realm_this_life = 4;
    host.session_mut()
        .heir_baselines
        .insert("start_stage".to_owned(), json!(0));
    host.session_mut().k_new_this_life = 6; // +1 discovery karma
    host.session_mut().karma = 0;

    // Retire peacefully at pinnacle -> triggers `credit_player_death_karma_checked`.
    // Base Formula A = 0 (heir stayed in start_realm 4) + 1 (6/6 discoveries) = 1.
    // Fresh milestones: gp (+2) + major (+1) + legendary (+2) + stage_climb (+2) = 7 -> capped at cap_per_life (6)!
    // Expected total karma earned = 1 + 6 = 7!
    let rep = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: true,
        },
    );
    assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");
    assert_eq!(
        host.session().karma,
        7,
        "Gen 2 heir must earn base(1) + capped fresh_bonus(6) = 7 Karma"
    );

    // `SuccessionDetailView.fresh_karma_breakdown` must surface the exact credited buckets summing to 6.
    match post_view(&mut host, ViewReq::SuccessionDetail) {
        Reply::SuccessionDetail(sd) => {
            let bd = sd
                .fresh_karma_breakdown
                .expect("fresh_karma_breakdown must be populated");
            assert_eq!(bd.get("great_project_patronage").copied(), Some(2));
            assert_eq!(bd.get("major_quest_clear").copied(), Some(1));
            assert_eq!(bd.get("legendary_quest_clear").copied(), Some(2));
            assert_eq!(bd.get("na_ht_stage_climb").copied(), Some(1));
            assert_eq!(bd.values().copied().sum::<i32>(), 6);
        }
        other => panic!("expected SuccessionDetail, got {other:?}"),
    }

    // Succeed to heir `p2` -> verify GP patronage inherits as `lineage_patron_ids`, so `p2` cannot
    // re-farm `great_project_patronage` fresh Karma on `gp_l1`!
    let succ = post_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: Some("p2".to_owned()),
            inherit_abode: Some(false),
            reattune_abode: Some(false),
            priority_item_ids: None,
            extra_perks: Some(0),
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    );
    assert!(matches!(succ, Reply::ActionAck { .. }), "got {succ:?}");
    let gp_after = host.db().great_projects.get("gp_l1").expect("gp_l1");
    assert_eq!(
        gp_after
            .patron_ids
            .as_ref()
            .and_then(|m| m.get("p2"))
            .and_then(Value::as_bool),
        Some(true)
    );
    assert_eq!(
        gp_after
            .extras
            .get("lineage_patron_ids")
            .and_then(|m| m.get("p2"))
            .and_then(Value::as_str),
        Some("p1")
    );
    // Live SuccessionDetailView for `p2` must NOT credit `great_project_patronage` on inherited GP.
    match post_view(&mut host, ViewReq::SuccessionDetail) {
        Reply::SuccessionDetail(sd) => {
            let has_gp = sd
                .fresh_karma_breakdown
                .as_ref()
                .is_some_and(|m| m.contains_key("great_project_patronage"));
            assert!(
                !has_gp,
                "inherited lineage GP patronage must not re-award great_project_patronage"
            );
        }
        other => panic!("expected SuccessionDetail, got {other:?}"),
    }
}

#[test]
fn t022_knowledge_carryover_extras_hygiene_natal_handoff_and_known_killer() {
    let gd = shared_gd();
    let (mut db, _, _, _, _) = make_estate_db(true, 600.0, 25.0, 2, true);
    let l2 = lid(2);
    let l99 = lid(99);
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Famous Jade Peak".to_owned(),
            kind: Some("mountain".to_owned()),
            famous: Some(true),
            region_id: Some("r1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l99,
        PlaceRecord {
            id: "l99".to_owned(),
            name: "Hidden Secret Vault".to_owned(),
            kind: Some("cave".to_owned()),
            hidden: Some(true),
            region_id: Some("r1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    // Add a killer child `p5` referenced ONLY in `session.last_death["killer"]` (T-125 parity).
    let killer_pid = pid(5);
    db.upsert_person(
        killer_pid,
        PersonRecord {
            id: "p5".to_owned(),
            name: "Betrayer Child".to_owned(),
            alive: true,
            realm_index: 0,
            parent_id: Some("p1".to_owned()),
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    let t1 = TieId::from_raw(1).unwrap_or_else(|| unreachable!("t1"));
    db.upsert_tie(
        t1,
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            pin: Some(json!({"su_do": "p1"})),
            ..TieRecord::default()
        },
    );

    if let Some(old) = db.people.get_mut(pid(1)) {
        old.birth_mode = Some("thien_dinh".to_owned());
        old.extras.insert(
            "achievements_unlocked".to_owned(),
            json!(["first_breakthrough"]),
        );
    }
    // Seed stale ancestor/transient flags + lazy NPC Natal Treasure + mid-errand on heir `p2`.
    if let Some(heir) = db.people.get_mut(pid(2)) {
        heir.natal_item_id = Some("i77".to_owned());
        heir.natal_base_seasons = Some(12);
        heir.natal_anchor_season = Some(4790); // current abs_season = 1200*4 + 0 = 4800 -> +10 = 22.0
        heir.extras
            .insert("last_death_killer".to_owned(), json!("p5"));
        heir.extras.insert("death_season".to_owned(), json!(2));
        heir.extras.insert("ascended".to_owned(), json!(true));
        heir.extras.insert("prior_player".to_owned(), json!(true));
        heir.extras
            .insert("utility_talisman:event".to_owned(), json!(true));
        heir.extras
            .insert("last_tribulation_result".to_owned(), json!({"waves": []}));
        heir.extras
            .insert("revealed_places".to_owned(), json!(["l99"]));
        heir.extras
            .insert("active_errand".to_owned(), json!("gather"));
    }

    let mut host = SimHost::new(2203);
    host.attach_game_data(Arc::clone(&gd));
    host.install_world_state(1200, 0, 2203, 1, db, false);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().life_over = true;
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "succession".to_owned();
    host.session_mut().karma = 10;
    host.session_mut()
        .last_death
        .insert("killer".to_owned(), json!("p5"));
    host.session_mut()
        .last_death
        .insert("ascended".to_owned(), json!(true));
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!(["l1", "l99"]));
    host.session_mut().knowledge.insert(
        "known".to_owned(),
        json!({
            "recipe:hoang_long_dan": true,
            "herb:thanh_tam_thao": true,
            "l99": true
        }),
    );
    host.session_mut().knowledge.insert(
        "seen".to_owned(),
        json!({"variant:loi": true, "place:l99": true}),
    );
    host.session_mut().knowledge.insert(
        "found".to_owned(),
        json!({"ancient_grotto": true, "l99": true}),
    );
    host.session_mut()
        .knowledge
        .insert("clues".to_owned(), json!([{"id": "c1"}]));
    host.session_mut()
        .knowledge
        .insert("crossed".to_owned(), json!(["l1->l99"]));

    // 1. `resolve_known_killer` blocks `p5` in both `SuccessionDetailView` and `SucceedLife`.
    match post_view(&mut host, ViewReq::SuccessionDetail) {
        Reply::SuccessionDetail(sd) => {
            assert!(
                !sd.heirs.iter().any(|h| h.person_id == "p5"),
                "killer p5 from session.last_death must be excluded from SuccessionDetailView.heirs"
            );
            assert!(sd.heirs.iter().any(|h| h.person_id == "p2"));
        }
        other => panic!("expected SuccessionDetail, got {other:?}"),
    }
    let bad_heir = post_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: Some("p5".to_owned()),
            inherit_abode: None,
            reattune_abode: None,
            priority_item_ids: None,
            extra_perks: None,
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    );
    assert!(
        matches!(bad_heir, Reply::Error { ref error } if error.code == "ineligible_heir"),
        "SucceedLife must reject killer p5 from session.last_death, got {bad_heir:?}"
    );

    // 2. Heir succession to `p2` preserves common geography & Codex, scrubs stale extras &
    //    `last_death`, materializes Natal Treasure tenure, and keeps mid-errand intact.
    let succ = post_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: Some("p2".to_owned()),
            inherit_abode: Some(false),
            reattune_abode: Some(false),
            priority_item_ids: None,
            extra_perks: Some(0),
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    );
    assert!(matches!(succ, Reply::ActionAck { .. }), "got {succ:?}");

    // Common geography (`l1` city + `l2` famous) preserved; hidden `l99` scrubbed!
    let places_arr = host
        .session()
        .knowledge
        .get("places")
        .and_then(Value::as_array)
        .expect("places seeded");
    assert!(places_arr.iter().any(|v| v.as_str() == Some("l1")));
    assert!(places_arr.iter().any(|v| v.as_str() == Some("l2")));
    assert!(
        !places_arr.iter().any(|v| v.as_str() == Some("l99")),
        "hidden local place l99 must not carry across succession"
    );

    // Codex entries preserved across succession; bare place keys & ephemeral clues/found/crossed cleared!
    let known = host
        .session()
        .knowledge
        .get("known")
        .and_then(Value::as_object)
        .expect("known preserved");
    assert_eq!(known.get("recipe:hoang_long_dan"), Some(&Value::Bool(true)));
    assert_eq!(known.get("herb:thanh_tam_thao"), Some(&Value::Bool(true)));
    assert_eq!(known.get("secret:ancient_grotto"), Some(&Value::Bool(true)));
    assert!(!known.contains_key("l99"));
    let seen = host
        .session()
        .knowledge
        .get("seen")
        .and_then(Value::as_object)
        .expect("seen preserved");
    assert_eq!(seen.get("variant:loi"), Some(&Value::Bool(true)));
    assert!(!seen.contains_key("place:l99"));
    assert!(!host.session().knowledge.contains_key("clues"));
    assert!(!host.session().knowledge.contains_key("crossed"));
    assert!(!host.session().knowledge.contains_key("found"));
    assert!(host.session().last_death.is_empty());
    let achs = host
        .session()
        .knowledge
        .get("achievements_unlocked")
        .and_then(Value::as_array)
        .expect("achievements carried");
    assert!(
        achs.iter()
            .any(|v| v.as_str() == Some("first_breakthrough"))
    );

    // Stale extras scrubbed on `p2`; mid-errand preserved; Natal tenure materialized (`12 + 10 = 22.0`).
    let heir = host.db().people.get(pid(2)).expect("p2");
    for stale in [
        "last_death_killer",
        "death_season",
        "ascended",
        "prior_player",
        "utility_talisman:event",
        "last_tribulation_result",
        "revealed_places",
    ] {
        assert!(
            !heir.extras.contains_key(stale),
            "stale ancestor/transient key '{stale}' must be scrubbed on heir"
        );
    }
    assert_eq!(
        heir.extras.get("active_errand").and_then(Value::as_str),
        Some("gather"),
        "mid-errand state must be preserved per GDD Edge Cases"
    );
    assert_eq!(heir.natal_seasons, Some(22.0));
    assert_eq!(heir.natal_base_seasons, None);
    assert_eq!(heir.natal_anchor_season, None);

    // 3. Subsequent Rebirth preserves Codex & common geography while clearing stale `heir_baselines`
    //    (keeping `__divine_*` keys intact) and `last_death`.
    host.session_mut()
        .heir_baselines
        .insert("__divine_keep".to_owned(), json!(1));
    host.session_mut()
        .last_death
        .insert("ascended".to_owned(), json!(true));
    host.session_mut().life_over = true;
    host.session_mut().playthrough_status = "succession".to_owned();
    host.db_mut()
        .set_person_alive(pid(2), false)
        .expect("kill p2");

    let reb = post_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: None,
            inherit_abode: Some(false),
            reattune_abode: Some(false),
            priority_item_ids: None,
            extra_perks: Some(0),
            rebirth_name: Some("Reborn Scholar".to_owned()),
            rebirth_gender: Some("f".to_owned()),
            rebirth_birth_mode: Some("thien_dinh".to_owned()),
            rebirth_origin_id: Some("tan_tu".to_owned()),
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    );
    assert!(matches!(reb, Reply::ActionAck { .. }), "got {reb:?}");
    assert!(host.session().last_death.is_empty());
    assert!(
        !host.session().heir_baselines.contains_key("start_realm"),
        "Rebirth must clear stale heir_baselines"
    );
    assert!(
        host.session().heir_baselines.contains_key("__divine_keep"),
        "Rebirth must preserve __divine_* baseline keys"
    );
    assert_eq!(
        host.session()
            .knowledge
            .get("known")
            .and_then(|m| m.get("recipe:hoang_long_dan")),
        Some(&Value::Bool(true)),
        "Codex known entries must survive Rebirth"
    );
    let reb_places = host
        .session()
        .knowledge
        .get("places")
        .and_then(Value::as_array)
        .expect("rebirth places seeded");
    assert!(reb_places.iter().any(|v| v.as_str() == Some("l1")));
    assert!(reb_places.iter().any(|v| v.as_str() == Some("l2")));
    assert!(!reb_places.iter().any(|v| v.as_str() == Some("l99")));
}

#[test]
fn t022_fresh_karma_credits_live_quest_status_and_kind_schema() {
    // `T022-P1-01`: live `QuestRecord` schema uses `status: "completed"` + `kind: "major"|"legendary"`
    // (and orphaned completions set `status: "completed"` + `ending: "orphaned_completed"`), with
    // zero `state`/`tier` keys and zero `player_milestones` flags.
    let gd = shared_gd();
    let (mut db, _, _, _, _) = make_estate_db(true, 300.0, 20.0, 0, true);
    let p1 = pid(1);
    let max_lvl = sim_rules::cultivation::ladder::level_cap(&gd);
    if let Some(p) = db.people.get_mut(p1) {
        p.alive = true;
        p.is_player = true;
        p.realm_index = 4;
        p.stage = 0;
        p.level = max_lvl;
        p.level_peak = max_lvl;
        p.birth_mode = Some("thien_dinh".to_owned());
        p.player_milestones = None;
    }
    let mut f_maj = OrdMap::new();
    f_maj.insert("player_id".to_owned(), json!("p1"));
    f_maj.insert("status".to_owned(), json!("completed"));
    f_maj.insert("kind".to_owned(), json!("major"));
    db.quests.insert(
        "q_live_major".to_owned(),
        QuestRecord {
            id: "q_live_major".to_owned(),
            fields: f_maj,
        },
    );
    let mut f_leg = OrdMap::new();
    f_leg.insert("person_id".to_owned(), json!("p1"));
    f_leg.insert("status".to_owned(), json!("completed"));
    f_leg.insert("ending".to_owned(), json!("orphaned_completed"));
    f_leg.insert("kind".to_owned(), json!("legendary"));
    db.quests.insert(
        "q_live_leg_orphan".to_owned(),
        QuestRecord {
            id: "q_live_leg_orphan".to_owned(),
            fields: f_leg,
        },
    );

    let mut host = SimHost::new(2211);
    host.attach_game_data(gd);
    host.install_world_state(1260, 0, 2211, 1, db, false);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    host.session_mut().continue_generation = 2;
    host.session_mut().is_heir_life = true;
    host.session_mut().start_realm_this_life = 4;
    host.session_mut().k_new_this_life = 0;
    host.session_mut().karma = 0;

    let rep = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: true,
        },
    );
    assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");
    assert_eq!(
        host.session().karma,
        3,
        "live status/kind major (+1) + orphaned legendary (+2) must award +3 fresh Karma"
    );
    match post_view(&mut host, ViewReq::SuccessionDetail) {
        Reply::SuccessionDetail(sd) => {
            let bd = sd.fresh_karma_breakdown.expect("breakdown present");
            assert_eq!(bd.get("major_quest_clear").copied(), Some(1));
            assert_eq!(bd.get("legendary_quest_clear").copied(), Some(2));
            assert_eq!(bd.values().copied().sum::<i32>(), 3);
        }
        other => panic!("expected SuccessionDetail, got {other:?}"),
    }
    let cred = host
        .session()
        .knowledge
        .get("fresh_karma_credited")
        .and_then(Value::as_object)
        .expect("fresh_karma_credited recorded");
    assert_eq!(
        cred.get("quest_major:q_live_major"),
        Some(&Value::Bool(true))
    );
    assert_eq!(
        cred.get("quest_legendary:q_live_leg_orphan"),
        Some(&Value::Bool(true))
    );
}

#[test]
fn t022_fresh_karma_rejects_incomplete_or_damaged_great_project() {
    // `T022-P1-02`: `dan_lo` has `max_stages = 3`; incomplete stages (1, 2) and damaged stage 3
    // must award 0 fresh Karma, while intact undamaged stage 3 awards +2.
    let gd = shared_gd();
    let max_lvl = sim_rules::cultivation::ladder::level_cap(&gd);
    for (case_label, stage, damaged_stage, expected_karma) in [
        ("stage_1_incomplete", 1_i64, 0_i64, 0_i64),
        ("stage_2_incomplete", 2_i64, 0_i64, 0_i64),
        ("stage_3_damaged", 3_i64, 1_i64, 0_i64),
        ("stage_3_complete_active", 3_i64, 0_i64, 2_i64),
    ] {
        let (mut db, _, _, _, _) = make_estate_db(true, 300.0, 20.0, 0, true);
        if let Some(p) = db.people.get_mut(pid(1)) {
            p.alive = true;
            p.is_player = true;
            p.realm_index = 4;
            p.stage = 0;
            p.level = max_lvl;
            p.level_peak = max_lvl;
            p.birth_mode = Some("thien_dinh".to_owned());
        }
        db.great_projects.insert(
            "gp_dan_lo".to_owned(),
            GreatProjectRecord {
                id: "gp_dan_lo".to_owned(),
                place_id: "l1".to_owned(),
                kind: "dan_lo".to_owned(),
                stage,
                damaged_stage,
                standing_state: "intact".to_owned(),
                patron_ids: Some(json!({"p1": true})),
                ..GreatProjectRecord::default()
            },
        );
        let mut host = SimHost::new(2212);
        host.attach_game_data(Arc::clone(&gd));
        host.install_world_state(1260, 0, 2212, 1, db, false);
        host.session_mut().player_id = "p1".to_owned();
        host.session_mut().playthrough_mode = "continue".to_owned();
        host.session_mut().playthrough_status = "active".to_owned();
        host.session_mut().continue_generation = 2;
        host.session_mut().is_heir_life = true;
        host.session_mut().start_realm_this_life = 4;
        host.session_mut().k_new_this_life = 0;
        host.session_mut().karma = 0;

        let rep = post_cmd(
            &mut host,
            Command::EndPlaythrough {
                retire_peacefully: true,
            },
        );
        assert!(
            matches!(rep, Reply::ActionAck { .. }),
            "{case_label}: {rep:?}"
        );
        assert_eq!(
            host.session().karma,
            expected_karma,
            "{case_label}: expected {expected_karma} Karma"
        );
    }
}

#[test]
fn t022_fresh_karma_breakdown_clamps_to_cap_and_preserves_uncredited_keys() {
    // `T022-P1-03` + `T022-NIT-01`: 9+ raw fresh Karma (`gp +2`, `major +1`, `legendary +2`,
    // `na_ht_stage_climb +2` across 2 stages, `ascension_clear +2`, `dao_stele_karma_boon +1`)
    // against `cap_per_life = 6` must clamp breakdown sum to exact `6`, credit ONLY `stage:p1:4:1`,
    // and leave `stage:p1:4:2`, `ascended:p1`, and `dao_stele_karma:p1` unburned.
    let gd = shared_gd();
    let (mut db, _, _, _, _) = make_estate_db(true, 400.0, 20.0, 0, true);
    let max_lvl = sim_rules::cultivation::ladder::level_cap(&gd);
    if let Some(p) = db.people.get_mut(pid(1)) {
        p.alive = true;
        p.is_player = true;
        p.realm_index = 4;
        p.stage = 2;
        p.level = max_lvl;
        p.level_peak = max_lvl;
        p.birth_mode = Some("thien_dinh".to_owned());
        p.extras
            .insert("dao_stele_karma_boons".to_owned(), json!(1));
    }
    db.great_projects.insert(
        "gp_cap".to_owned(),
        GreatProjectRecord {
            id: "gp_cap".to_owned(),
            place_id: "l1".to_owned(),
            kind: "dan_lo".to_owned(),
            stage: 3,
            damaged_stage: 0,
            standing_state: "intact".to_owned(),
            patron_ids: Some(json!({"p1": true})),
            ..GreatProjectRecord::default()
        },
    );
    for (qid, kind) in [("q_cap_m", "major"), ("q_cap_l", "legendary")] {
        let mut f = OrdMap::new();
        f.insert("player_id".to_owned(), json!("p1"));
        f.insert("status".to_owned(), json!("completed"));
        f.insert("kind".to_owned(), json!(kind));
        db.quests.insert(
            qid.to_owned(),
            QuestRecord {
                id: qid.to_owned(),
                fields: f,
            },
        );
    }

    let mut host = SimHost::new(2213);
    host.attach_game_data(Arc::clone(&gd));
    host.install_world_state(1270, 0, 2213, 1, db, false);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    host.session_mut().continue_generation = 2;
    host.session_mut().is_heir_life = true;
    host.session_mut().start_realm_this_life = 4;
    host.session_mut()
        .heir_baselines
        .insert("start_stage".to_owned(), json!(0));
    host.session_mut().k_new_this_life = 0;
    host.session_mut().karma = 0;
    host.session_mut().tribulation_enabled = false;

    // Trigger genuine ascension via `Command::AttemptAscension` (`ascended = true`, base 25 + cap 6 = 31).
    let rep = post_cmd(&mut host, Command::AttemptAscension);
    assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");
    assert_eq!(
        host.session().karma,
        31,
        "ascension base(25) + capped fresh_bonus(6) must equal 31"
    );
    assert_eq!(
        host.session()
            .last_death
            .get("fresh_karma_bonus")
            .and_then(Value::as_i64),
        Some(6)
    );
    match post_view(&mut host, ViewReq::SuccessionDetail) {
        Reply::SuccessionDetail(sd) => {
            let bd = sd.fresh_karma_breakdown.expect("breakdown present");
            assert_eq!(bd.values().copied().sum::<i32>(), 6);
            assert_eq!(bd.get("great_project_patronage").copied(), Some(2));
            assert_eq!(bd.get("major_quest_clear").copied(), Some(1));
            assert_eq!(bd.get("legendary_quest_clear").copied(), Some(2));
            assert_eq!(bd.get("na_ht_stage_climb").copied(), Some(1));
            assert!(!bd.contains_key("ascension_clear"));
            assert!(!bd.contains_key("dao_stele_karma_boon"));
        }
        other => panic!("expected SuccessionDetail, got {other:?}"),
    }
    let cred = host
        .session()
        .knowledge
        .get("fresh_karma_credited")
        .and_then(Value::as_object)
        .expect("fresh_karma_credited present");
    assert_eq!(cred.get("stage:p1:4:1"), Some(&Value::Bool(true)));
    assert!(
        !cred.contains_key("stage:p1:4:2"),
        "second unrewarded stage climb key must NOT be burned"
    );
    assert!(
        !cred.contains_key("ascended:p1"),
        "unrewarded ascension_clear key must NOT be burned"
    );
    assert!(
        !cred.contains_key("dao_stele_karma:p1"),
        "unrewarded dao_stele_karma_boon key must NOT be burned"
    );
}

#[test]
fn t022_p2_sandbox_latch_gen_gate_legacy_known_array_and_reattune_failure() {
    let gd = shared_gd();
    let (mut db, _, _, _, _) = make_estate_db(true, 10.0, 0.0, 0, true);
    // Give predecessor a Grade-3 abode (`reattune_fee = 200 LT`), while heir gets only 5 LT -> reattune fails!
    if let Some(pl) = db.places.get_mut(lid(1)) {
        pl.owner_key = Some(json!("p1"));
        pl.qi = Some(json!({
            "abode": {"owner": "p1", "grade": 3, "state": "claimed"}
        }));
    }
    if let Some(old) = db.people.get_mut(pid(1)) {
        old.home_id = Some("l1".to_owned());
        old.abode_grade = Some(3);
        old.birth_mode = Some("thien_dinh".to_owned());
    }
    if let Some(heir) = db.people.get_mut(pid(2)) {
        heir.abode_unpaid = Some(2);
    }

    let mut host = SimHost::new(2214);
    host.attach_game_data(Arc::clone(&gd));
    host.install_world_state(1280, 0, 2214, 1, db, false);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().life_over = true;
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "succession".to_owned();
    host.session_mut().fated_continue_generation = 1;
    // Legacy `Value::Array` `known` bucket + `found` secret (`T022-P2-02`).
    host.session_mut()
        .knowledge
        .insert("known".to_owned(), json!(["recipe:legacy_pill", "l99"]));
    host.session_mut()
        .knowledge
        .insert("found".to_owned(), json!({"secret_vault": true}));

    let succ = post_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: Some("p2".to_owned()),
            inherit_abode: Some(true),
            reattune_abode: Some(true),
            priority_item_ids: None,
            extra_perks: Some(0),
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    );
    assert!(matches!(succ, Reply::ActionAck { .. }), "got {succ:?}");

    // `T022-P2-02`: legacy Array entry `recipe:legacy_pill` preserved alongside promoted `secret:secret_vault`.
    let known = host
        .session()
        .knowledge
        .get("known")
        .and_then(Value::as_object)
        .expect("known promoted to object");
    assert_eq!(known.get("recipe:legacy_pill"), Some(&Value::Bool(true)));
    assert_eq!(known.get("secret:secret_vault"), Some(&Value::Bool(true)));
    assert!(!known.contains_key("l99"));

    // `T022-P2-03`: failed reattune (only 5 LT < 200 LT fee) must NOT stamp `abode_reattuned` or clear `abode_unpaid`.
    let p2 = host.db().people.get(pid(2)).expect("p2");
    assert_eq!(p2.abode_grade, Some(2));
    assert_eq!(p2.abode_unpaid, Some(2));
    assert!(!p2.extras.contains_key("abode_reattuned"));

    // `T022-P2-01`: sandbox-latched Rebirth must NOT increment `fated_continue_generation`.
    assert_eq!(host.session().fated_continue_generation, 2);
    host.db_mut().world.w_observer_state = Some(OrdMap::from_iter([
        ("id".to_owned(), json!("w_observer_state")),
        ("sandbox_latched".to_owned(), json!(true)),
    ]));
    host.session_mut().life_over = true;
    host.session_mut().playthrough_status = "succession".to_owned();
    host.db_mut()
        .set_person_alive(pid(2), false)
        .expect("kill p2");
    let reb = post_cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: None,
            inherit_abode: Some(false),
            reattune_abode: Some(false),
            priority_item_ids: None,
            extra_perks: Some(0),
            rebirth_name: Some("Latched Reborn".to_owned()),
            rebirth_gender: Some("m".to_owned()),
            rebirth_birth_mode: Some("thien_dinh".to_owned()),
            rebirth_origin_id: Some("tan_tu".to_owned()),
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    );
    assert!(matches!(reb, Reply::ActionAck { .. }), "got {reb:?}");
    assert_eq!(
        host.session().fated_continue_generation,
        2,
        "sandbox-latched Rebirth must NOT increment fated_continue_generation"
    );
}
