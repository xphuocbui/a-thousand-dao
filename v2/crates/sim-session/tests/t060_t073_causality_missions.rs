//! Wave 6A Lane 2 integration & regression suite covering `T-073` (S2 <-> S8.3 Causality Gap)
//! and `T-060` (Actionable `mission()` & `explore()` contracts/leads, guarded loot, first-win-per-Way
//! sparring mastery, and live event duel replay routing for `EventDialogueModal` -> `FightScreen`).

use std::error::Error;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{Command, PendingModalPayload, Reply, TurnVerb, ViewReq, WireRequest};
use sim_core::{AuctionId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::{
    AuctionRecord, FsAssetSource, GameData, ItemRecord, MarketRecord, PersonRecord,
    PersonTechRecord, PlaceRecord, RegionRecord, SectRecord, TieRecord,
};
use sim_session::SimHost;
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::agency::ambition::{
    AmbitionWorldContext, GOAL_CULTIVATE_DILIGENTLY, score_ambitions_with_context,
};
use sim_story::agency::ambition_pull::WorldPullSnapshot;
use sim_story::agency::arcs::{ArcDuelRequest, preview_arc_loser_fatal_prob, resolve_arc_duel};
use sim_story::agency::config_loader::agency_config_from_game_data;
use sim_story::agency::dynamic_ages::{DynamicAgesConfig, resolve_ruin_delve};
use sim_story::agency::tier_cadence::derived_floor;
use sim_story::agency::{AgencyConfig, tick_s8_3_agency};
use sim_story::events::live_event_to_pending_json;
use sim_story::events::pulse::store_pending_event;
use sim_story::events::stories::{ChoiceOutcome, EventCheck, EventChoice, EventEffect, LiveEvent};
use sim_world::auctions::clearing::resolve_auction_npc_only;
use sim_world::demographics::s2_bt_helpers::{BtStepCtx, npc_bt_step_chance, s2_extra_cult_pct};
use sim_world::demographics::{
    EXTRA_BREAKTHROUGH_CATALYST, EXTRA_BT_CATALYST_REROLL_REALM, EXTRA_DAO_INJURY, S2Config,
    grant_breakthrough_catalyst, inflict_dao_injury, read_breakthrough_catalyst, read_dao_injury,
    run_s2_people, tick_s2_causality_modifiers,
};
use sim_world::tick_ctx::{ActorClaims, TickCtx};

type Res = Result<(), Box<dyn Error>>;

fn load_gd() -> Result<Arc<GameData>, Box<dyn Error>> {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let src = FsAssetSource::new(manifest_dir.join("../../../assets/data"), None);
    Ok(Arc::new(GameData::load(&src)?))
}

fn nz(n: u32) -> NonZeroU32 {
    NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN)
}

fn send_cmd(host: &mut SimHost, command: Command) -> Result<Reply, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn send_view(host: &mut SimHost, view: ViewReq) -> Result<Reply, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn build_mission_explore_host(
    seed: u64,
    gd: Arc<GameData>,
) -> Result<(SimHost, PersonId, PersonId, PersonId), Box<dyn Error>> {
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);

    let reg: RegionRecord =
        serde_json::from_str(r#"{"id":"r1","name":"Thanh Châu","continent_id":1}"#)?;
    host.db_mut()
        .regions
        .insert_with_id(RegionId::new(nz(1)), reg);

    let pl: PlaceRecord = serde_json::from_str(
        r#"{"id":"l1","name":"Bạch Vân Tông Điện","region_id":"r1","kind":"sect_hall","sect_id":"s1","bounties":true,"market":true,"danger":1,"tile":[10,10],"herb_site":{"main_herb":"ngung_khi_thao"},"qi":{"density":1.3,"shares":{"moc":0.4,"hoa":0.3,"tho":0.3}}}"#,
    )?;
    host.db_mut().places.insert_with_id(PlaceId::new(nz(1)), pl);

    let sect: SectRecord = serde_json::from_str(
        r#"{"id":"s1","key":"bach_van","name":"Bạch Vân Tông","kind":"major","status":"active","hq_place_id":"l1","places":["l1"]}"#,
    )?;
    let sid = SectId::new(nz(1));
    host.db_mut().sects.insert_with_id(sid, sect);
    let sect2: SectRecord = serde_json::from_str(
        r#"{"id":"s2","key":"hac_phong","name":"Hắc Phong Môn","kind":"minor","status":"active","hq_place_id":"l1","places":[]}"#,
    )?;
    let sid2 = SectId::new(nz(2));
    host.db_mut().sects.insert_with_id(sid2, sect2);
    host.db_mut().markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            ..MarketRecord::default()
        },
    );

    let p_id = PersonId::new(nz(1));
    let mut player = PersonRecord {
        id: "p1".to_owned(),
        name: "Hàn Lập".to_owned(),
        alive: true,
        is_player: true,
        age: 26.0,
        realm_index: 2,
        stage: 2,
        level: 65,
        level_peak: 65,
        tu_vi: 400.0,
        vitality: 1.0,
        tree_points: Some(5),
        sect_id: Some("s1".to_owned()),
        sect_rank: Some("noi_mon".to_owned()),
        location_id: Some("l1".to_owned()),
        power: Some(900.0),
        ..PersonRecord::default()
    };
    player
        .techniques
        .insert("truong_sinh_quyet".to_owned(), PersonTechRecord::default());
    player.linh_can = Some(json!({"elements": {"moc": 85.0, "hoa": 75.0}}));
    host.db_mut().upsert_person(p_id, player);

    // Peer 1: weaker same-place sparring rival carrying a distinct Dao Way & equipped weapon.
    let opp1 = PersonId::new(nz(2));
    let mut peer1 = PersonRecord {
        id: "p2".to_owned(),
        name: "Lý Thanh Phong".to_owned(),
        alive: true,
        age: 24.0,
        realm_index: 1,
        stage: 0,
        level: 11,
        level_peak: 11,
        vitality: 0.7,
        sect_id: Some("s1".to_owned()),
        sect_rank: Some("ngoai_mon".to_owned()),
        location_id: Some("l1".to_owned()),
        power: Some(90.0),
        way_nodes_open: Some(json!({"kiem_dao": [1, 2]})),
        ..PersonRecord::default()
    };
    peer1.techniques.insert(
        "thanh_phong_kiem_quyet".to_owned(),
        PersonTechRecord::default(),
    );
    peer1.linh_can = Some(json!({"elements": {"kim": 70.0}}));
    host.db_mut().upsert_person(opp1, peer1);
    let w_iid = ItemId::new(nz(10));
    host.db_mut().upsert_item(
        w_iid,
        ItemRecord {
            id: "i10".to_owned(),
            name: Some("Azure Gale Blade".to_owned()),
            kind: Some("artifact".to_owned()),
            owner_id: Some("p2".to_owned()),
            grade: Some(1),
            tier: Some(1),
            ..ItemRecord::default()
        },
    );
    if let Some(p2) = host.db_mut().people.get_mut(opp1) {
        p2.equipped = Some(json!({"weapon": "i10"}));
    }

    // Peer 2: rival-sect adversary carrying a different Way (never recruited into s1 during rollover).
    let opp2 = PersonId::new(nz(3));
    let mut peer2 = PersonRecord {
        id: "p3".to_owned(),
        name: "Hắc Phong Đạo Nhân".to_owned(),
        alive: true,
        age: 31.0,
        realm_index: 1,
        stage: 0,
        level: 12,
        level_peak: 12,
        vitality: 0.7,
        sect_id: Some("s2".to_owned()),
        sect_rank: Some("ngoai_mon".to_owned()),
        location_id: Some("l1".to_owned()),
        power: Some(95.0),
        way_nodes_open: Some(json!({"hoa_dao": [1]})),
        ..PersonRecord::default()
    };
    peer2.linh_can = Some(json!({"elements": {"hoa": 68.0}}));
    host.db_mut().upsert_person(opp2, peer2);

    host.db_mut().ledger.set_player_id_raw(Some(p_id));
    host.db_mut().ledger.seed_balance(&Holder::Player, 500.0);
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Sect(sid), 50_000.0);
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Sect(sid2), 20_000.0);
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 25_000.0);
    host.db_mut()
        .ledger
        .begin_season(&[p_id, opp1, opp2], &[sid, sid2]);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    host.session_mut().season = 1;
    host.session_mut().pending_event = json!({});
    Ok((host, p_id, opp1, opp2))
}

#[test]
fn t073_s83_delve_auction_defeat_feed_s2_modifiers_and_decay_deterministically() -> Res {
    let gd = load_gd()?;
    let ag_cfg = agency_config_from_game_data(&gd);
    let cult_def = ag_cfg
        .ambitions
        .iter()
        .find(|a| a.id == GOAL_CULTIVATE_DILIGENTLY)
        .expect("cultivate_diligently in npc_agency.json");
    assert!(
        (cult_def.base_weight - 4.0).abs() < 1e-6,
        "npc_agency.json cultivate_diligently.base_weight must drop 7.5 -> 4.0, got {}",
        cult_def.base_weight
    );
    assert_eq!(cult_def.calm_base_weight, Some(7.5));
    assert_eq!(cult_def.hotspot_base_weight, Some(4.0));

    let mut db = WorldDb::new();
    let l1 = PlaceId::new(nz(1));
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Cổ Phế Tích".to_owned(),
            region_id: Some("r1".to_owned()),
            market: Some(true),
            open: Some(json!(true)),
            ..PlaceRecord::default()
        },
    );
    let p1 = PersonId::new(nz(1));
    let p2 = PersonId::new(nz(2));
    let p3 = PersonId::new(nz(3));
    for (id, name, realm) in [(p1, "Thẩm Nghi", 1), (p2, "Tần Mặc", 1), (p3, "Cố Hàn", 1)]
    {
        let mut rec = PersonRecord {
            id: id.to_string(),
            name: name.to_owned(),
            alive: true,
            age: 40.0,
            realm_index: realm,
            stage: 3,
            level: 40,
            level_peak: 40,
            location_id: Some("l1".to_owned()),
            power: Some(200.0),
            ..PersonRecord::default()
        };
        rec.bt_fate = Some(sim_data::records_entities::BtFateRecord {
            realm: Some(1),
            ok: Some(false),
            authored: None,
        });
        db.upsert_person(id, rec);
        db.ledger.seed_balance(&Holder::Npc(id), 2_000.0);
    }
    // 1. S8.3 ruin delve feeds visible `breakthrough_catalyst` and clears stalled bt_fate.
    let mut ledgers = OrdMap::new();
    ledgers.insert(
        "ruins".to_owned(),
        json!([{
            "id": "ruin_1",
            "place_id": "l1",
            "stash_acct": "stash:ruin:ruin_1",
            "salvage_eligible": true
        }]),
    );
    db.world.w_world_ledgers = Some(ledgers);
    db.ledger
        .seed_balance(&Holder::Stash(MarketKey("ruin:ruin_1".to_owned())), 300.0);
    db.ledger.begin_season(&[p1, p2, p3], &[]);

    let delve = resolve_ruin_delve(
        &mut db,
        "ruin_1",
        p1,
        None,
        200.0,
        &DynamicAgesConfig::default(),
    );
    assert!(delve.ok, "ruin delve failed: {}", delve.reason);
    let p1_rec = db.people.get(p1).expect("p1");
    let cat1 = read_breakthrough_catalyst(p1_rec);
    assert!(cat1.bonus >= 0.08, "delve must grant breakthrough_catalyst");
    assert!(cat1.seasons_left >= 10);
    assert!(p1_rec.extras.contains_key(EXTRA_BREAKTHROUGH_CATALYST));
    assert!(
        p1_rec.bt_fate.is_none(),
        "acquiring catalyst must clear stalled non-authored bt_fate.ok=false"
    );

    // 2. Auction win feeds visible `breakthrough_catalyst`.
    let pill_id = ItemId::new(nz(50));
    db.upsert_item(
        pill_id,
        ItemRecord {
            id: "i50".to_owned(),
            name: Some("Trúc Cơ Đan".to_owned()),
            kind: Some("pill".to_owned()),
            rarity: Some(2),
            value: Some(150.0),
            ..ItemRecord::default()
        },
    );
    let aid = AuctionId::new(nz(1));
    db.auctions.insert_with_id(
        aid,
        AuctionRecord {
            id: "c1".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            market_sect_id: "s1".to_owned(),
            status: "open".to_owned(),
            lots: vec![json!({
                "lot_id": "lot_1",
                "item_id": "i50",
                "reserve": 50,
                "base_value": 120.0,
                "status": "pending"
            })],
            live_state: Some(json!({
                "active": true,
                "lot_idx": 0,
                "leader_id": "p2",
                "current_bid": 120,
                "bidders": [{
                    "npc_id": "p2",
                    "sect_id": "",
                    "cash_max": 2000,
                    "wtp_eff": 500,
                    "passed": false
                }]
            })),
            ..AuctionRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(p2), 2_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 5_000.0);
    let _ = resolve_auction_npc_only(&mut db, aid, 4800, None, false);
    let cat2 = read_breakthrough_catalyst(db.people.get(p2).expect("p2"));
    assert!(
        cat2.bonus >= 0.10,
        "NPC auction win of pill must grant breakthrough_catalyst, got {cat2:?}"
    );

    // 3. S8.3 non-lethal arc duel defeat feeds visible `dao_injury` on loser & catalyst on winner.
    let duel_out = resolve_arc_duel(
        &mut db,
        &ArcDuelRequest {
            lead_a: p2,
            lead_b: p3,
            is_nonlethal_spar: false,
            base_fatal_prob: 0.0,
            year: 1200,
            season: 0,
            abs_season: 4800,
            seed: 99,
            arc_id: "arc_t073".to_owned(),
            upset_threshold: 0.35,
        },
    );
    assert!(!duel_out.lethal);
    let loser_rec = db.people.get(duel_out.loser).expect("loser");
    let inj = read_dao_injury(loser_rec);
    assert!(
        inj.severity >= 0.25 && inj.seasons_left >= 8,
        "non-lethal S8.3 defeat must inflict visible dao_injury, got {inj:?}"
    );
    assert!(loser_rec.extras.contains_key(EXTRA_DAO_INJURY));

    // 4. Verify S2 breakthrough step chance & cult pct respond strictly to catalyst & dao_injury.
    let ctx = BtStepCtx {
        realm_idx: 1,
        snap_tc: 10,
        snap_kd: 5,
        snap_na: 1,
        snap_ht: 0,
        apply_live_macro: false,
        bt_mult: 1.0,
    };
    let clean_p = PersonRecord {
        id: "p99".to_owned(),
        name: "Baseline".to_owned(),
        alive: true,
        realm_index: 1,
        stage: 3,
        ..PersonRecord::default()
    };
    let base_step = npc_bt_step_chance(&db, &clean_p, Some(&gd), ctx);
    let base_cult = s2_extra_cult_pct(&db, &clean_p);
    let cat_step = npc_bt_step_chance(&db, db.people.get(p1).expect("p1"), Some(&gd), ctx);
    let cat_cult = s2_extra_cult_pct(&db, db.people.get(p1).expect("p1"));
    assert!(
        cat_step > base_step + 0.05 && cat_cult > base_cult + 5.0,
        "breakthrough_catalyst must raise S2 step chance & cult speed: base=({base_step},{base_cult}), cat=({cat_step},{cat_cult})"
    );
    // Clear catalyst on loser to isolate pure dao_injury suppression.
    let mut pure_inj = clean_p.clone();
    pure_inj.extras.insert(
        EXTRA_DAO_INJURY.to_owned(),
        json!({"severity": 0.35, "seasons_left": 5, "source": "arc_defeat"}),
    );
    let inj_step = npc_bt_step_chance(&db, &pure_inj, Some(&gd), ctx);
    assert!(
        inj_step < base_step,
        "dao_injury must suppress S2 breakthrough step chance: inj={inj_step} vs base={base_step}"
    );

    // 5. S2 tick deterministically decays seasons_left & hashes identically across replays.
    if let Some(p) = db.people.get_mut(p3) {
        p.extras.shift_remove(EXTRA_DAO_INJURY);
        p.extras.shift_remove(EXTRA_BREAKTHROUGH_CATALYST);
    }
    let mut db_clone = db.clone();
    let _ = grant_breakthrough_catalyst(&mut db, p3, 0.10, 10.0, 2, "test");
    let _ = grant_breakthrough_catalyst(&mut db_clone, p3, 0.10, 10.0, 2, "test");
    let _ = inflict_dao_injury(&mut db, p3, 0.25, 1, "test");
    let _ = inflict_dao_injury(&mut db_clone, p3, 0.25, 1, "test");
    let mut rng_a = GodotPcg32::from_seed(777);
    let mut rng_b = GodotPcg32::from_seed(777);
    let _ = run_s2_people(&mut db, &S2Config::default(), 1200, 1, 777, &mut rng_a);
    let _ = run_s2_people(
        &mut db_clone,
        &S2Config::default(),
        1200,
        1,
        777,
        &mut rng_b,
    );
    assert_eq!(
        serde_json::to_string(&db)?,
        serde_json::to_string(&db_clone)?,
        "S2 modifier decay must be 100% deterministic"
    );
    assert!(
        read_dao_injury(db.people.get(p3).expect("p3")).severity == 0.0,
        "1-season dao_injury must expire and prune cleanly after 1 S2 tick"
    );
    assert_eq!(
        read_breakthrough_catalyst(db.people.get(p3).expect("p3")).seasons_left,
        1,
        "2-season catalyst must decay to 1 season left after 1 S2 tick"
    );
    Ok(())
}

#[test]
fn t073_hotspot_cultivate_drop_and_chosen_one_warring_elder_priority_hooks() -> Res {
    let gd = load_gd()?;
    let ag_cfg = agency_config_from_game_data(&gd);
    let mut db = WorldDb::new();
    let l_calm = PlaceId::new(nz(1));
    let l_hot = PlaceId::new(nz(2));
    let l_war = PlaceId::new(nz(3));
    db.upsert_place(
        l_calm,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Quiet Valley".to_owned(),
            region_id: Some("r1".to_owned()),
            open: Some(json!(true)),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l_hot,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Ancient Secret Realm".to_owned(),
            region_id: Some("r2".to_owned()),
            kind: Some("secret_realm".to_owned()),
            open: Some(json!(true)),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l_war,
        PlaceRecord {
            id: "l3".to_owned(),
            name: "Crimson Citadel".to_owned(),
            region_id: Some("r3".to_owned()),
            open: Some(json!(true)),
            ..PlaceRecord::default()
        },
    );
    let s_war = SectId::new(nz(1));
    db.upsert_sect(
        s_war,
        SectRecord {
            id: "s1".to_owned(),
            key: "war_sect".to_owned(),
            name: "Crimson Saber Sect".to_owned(),
            status: Some("active".to_owned()),
            hq_place_id: Some("l3".to_owned()),
            relation: Some(json!({"s2": "war"})),
            ..SectRecord::default()
        },
    );

    let p_calm_id = PersonId::new(nz(1));
    let p_hot_id = PersonId::new(nz(2));
    let p_chosen_id = PersonId::new(nz(3));
    let p_elder_id = PersonId::new(nz(4));
    let p_watched_id = PersonId::new(nz(5));

    let calm_npc = PersonRecord {
        id: "p1".to_owned(),
        name: "Calm Disciple".to_owned(),
        alive: true,
        realm_index: 1,
        location_id: Some("l1".to_owned()),
        ..PersonRecord::default()
    };
    let hot_npc = PersonRecord {
        id: "p2".to_owned(),
        name: "Hotspot Disciple".to_owned(),
        alive: true,
        realm_index: 1,
        location_id: Some("l2".to_owned()),
        ..PersonRecord::default()
    };
    let mut chosen = PersonRecord {
        id: "p3".to_owned(),
        name: "Sculpted Chosen One".to_owned(),
        alive: true,
        realm_index: 0,
        location_id: Some("l2".to_owned()),
        ..PersonRecord::default()
    };
    chosen
        .extras
        .insert("sculpted_chosen_one".to_owned(), Value::Bool(true));

    let war_elder = PersonRecord {
        id: "p4".to_owned(),
        name: "Warring Elder".to_owned(),
        alive: true,
        realm_index: 1,
        sect_id: Some("s1".to_owned()),
        sect_rank: Some("truong_lao".to_owned()),
        location_id: Some("l3".to_owned()),
        ..PersonRecord::default()
    };
    let mut watched_only = calm_npc.clone();
    watched_only.id = "p5".to_owned();
    watched_only.observer_watched = Some(true);

    db.upsert_person(p_calm_id, calm_npc.clone());
    db.upsert_person(p_hot_id, hot_npc.clone());
    db.upsert_person(p_chosen_id, chosen.clone());
    db.upsert_person(p_elder_id, war_elder.clone());
    db.upsert_person(p_watched_id, watched_only.clone());

    let wp = WorldPullSnapshot::from_db(&db);
    assert!(!wp.is_near_hotspot(&calm_npc));
    assert!(wp.is_near_hotspot(&hot_npc));
    assert!(wp.is_warring_elder(&war_elder));

    // Tier-1 cultivate_diligently score drops sharply near hotspots (7.5 -> 4.0 base).
    let sc_calm = score_ambitions_with_context(
        &calm_npc,
        1,
        4800,
        &ag_cfg.ambitions,
        100.0,
        false,
        AmbitionWorldContext {
            tie_mask: 0,
            world_pull: Some(&wp),
        },
    );
    let sc_hot = score_ambitions_with_context(
        &hot_npc,
        1,
        4800,
        &ag_cfg.ambitions,
        100.0,
        false,
        AmbitionWorldContext {
            tie_mask: 0,
            world_pull: Some(&wp),
        },
    );
    let c_calm = sc_calm
        .get(GOAL_CULTIVATE_DILIGENTLY)
        .copied()
        .unwrap_or(0.0);
    let c_hot = sc_hot
        .get(GOAL_CULTIVATE_DILIGENTLY)
        .copied()
        .unwrap_or(0.0);
    assert!(
        c_hot < c_calm * 0.65,
        "hotspot Tier-1 cultivate_diligently must drop from 7.5 to 4.0 base: calm={c_calm}, hot={c_hot}"
    );

    // Sculpted chosen ones & warring elders receive Tier-0 priority agency floor & strong drama pull.
    assert_eq!(derived_floor(&chosen, &db), 0);
    assert_eq!(derived_floor(&war_elder, &db), 0);
    let sc_chosen = score_ambitions_with_context(
        &chosen,
        0,
        4800,
        &ag_cfg.ambitions,
        100.0,
        false,
        AmbitionWorldContext {
            tie_mask: 0,
            world_pull: Some(&wp),
        },
    );
    let chosen_sr = sc_chosen
        .get("explore_secret_realm")
        .copied()
        .unwrap_or(0.0);
    assert!(
        chosen_sr > 3.5,
        "sculpted chosen one must have boosted dramatic ambition pull, got {chosen_sr}"
    );
    let sc_elder = score_ambitions_with_context(
        &war_elder,
        0,
        4800,
        &ag_cfg.ambitions,
        100.0,
        false,
        AmbitionWorldContext {
            tie_mask: 0,
            world_pull: Some(&wp),
        },
    );
    let elder_serve = sc_elder.get("serve_sect").copied().unwrap_or(0.0);
    assert!(
        elder_serve > 5.0,
        "warring elder must have strong war-front serve_sect pull, got {elder_serve}"
    );

    // ADR-0017 Observer invariance: `observer_watched` alone never changes floor or ambition scores.
    assert_eq!(
        derived_floor(&watched_only, &db),
        derived_floor(&calm_npc, &db)
    );
    let sc_watched = score_ambitions_with_context(
        &watched_only,
        1,
        4800,
        &ag_cfg.ambitions,
        100.0,
        false,
        AmbitionWorldContext {
            tie_mask: 0,
            world_pull: Some(&wp),
        },
    );
    assert_eq!(sc_watched, sc_calm);
    Ok(())
}

#[test]
fn t060_world_summary_surfaces_contracts_leads_and_mission_way_spar_mastery() -> Res {
    let gd = load_gd()?;
    let (mut host, p_id, _opp1, _opp2) = build_mission_explore_host(202601, gd)?;

    let hash_before = host.sim_hash();
    let Reply::WorldSummary(ws) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(
        host.sim_hash(),
        hash_before,
        "read-only WorldSummary must not mutate sim_hash"
    );

    let contracts = ws
        .mission_contracts
        .expect("mission_contracts at sect hall");
    assert!(
        (2..=3).contains(&contracts.len()),
        "expected 2-3 local mission contracts, got {}",
        contracts.len()
    );
    let spar_c = contracts
        .iter()
        .find(|c| c.kind == "way_spar")
        .expect("way_spar contract present");
    assert_eq!(spar_c.adversary_id.as_deref(), Some("p2"));
    assert!(
        !spar_c.adversary_kit.is_empty(),
        "adversary kit preview must be populated"
    );
    assert_eq!(spar_c.adversary_way_id.as_deref(), Some("kiem_dao"));
    assert!(
        spar_c.first_win_way_mastery_bonus,
        "unclaimed kiem_dao sparring mastery must show first_win_way_mastery_bonus=true"
    );

    let leads = ws.explore_leads.expect("explore_leads at valid place");
    assert!(
        (2..=3).contains(&leads.len()),
        "expected 2-3 local exploration leads, got {}",
        leads.len()
    );
    let guarded = leads
        .iter()
        .find(|l| l.kind == "guarded_cache")
        .expect("guarded_cache lead present");
    assert!(guarded.guarded);
    assert_eq!(guarded.adversary_id.as_deref(), Some("p3"));
    assert!(!guarded.adversary_kit.is_empty());

    // Execute the selected `way_spar` mission contract.
    let pts_before = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.tree_points)
        .unwrap_or(0);
    let rep = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: Some(spar_c.contract_id.clone()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    let Reply::SeasonReport {
        money_gap,
        turn_receipt: Some(receipt),
        ..
    } = rep
    else {
        panic!("expected SeasonReport with turn_receipt, got {rep:?}");
    };
    assert!(
        money_gap.abs() < 1e-5,
        "Formula H conservation broken: {money_gap}"
    );
    assert_eq!(
        receipt.selected_target_id.as_deref(),
        Some(spar_c.contract_id.as_str())
    );
    let fid = receipt
        .fight_id
        .expect("way_spar mission must emit live fight_id");
    assert_eq!(
        receipt.way_mastery_way_id.as_deref(),
        Some("kiem_dao"),
        "first win against kiem_dao peer must award first-win Way mastery"
    );
    let pts_after = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.tree_points)
        .unwrap_or(0);
    assert!(
        pts_after > pts_before,
        "first-win-per-Way mastery must grant +1 tree_points: before={pts_before}, after={pts_after}"
    );

    // Fetch live FightPlayback for the recorded mission spar fight_id!
    let Reply::FightPlayback(pb) = send_view(
        &mut host,
        ViewReq::FightPlayback {
            fight_id: Some(fid.clone()),
        },
    )?
    else {
        panic!("expected FightPlayback for mission spar");
    };
    assert_eq!(pb.fight_id, fid);
    assert!(
        !pb.log_rows.is_empty(),
        "mission spar replay must contain live combat log rows"
    );

    // Re-query WorldSummary: kiem_dao first-win mastery is now claimed (`false`)!
    let Reply::WorldSummary(ws2) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    let spar_c2 = ws2
        .mission_contracts
        .expect("contracts")
        .into_iter()
        .find(|c| c.kind == "way_spar")
        .expect("way_spar");
    assert!(
        !spar_c2.first_win_way_mastery_bonus,
        "claimed Way must no longer advertise first_win_way_mastery_bonus"
    );

    // Second win against the same kiem_dao peer must NOT double-award tree_points.
    let pts_mid = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.tree_points)
        .unwrap_or(0);
    let rep2 = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: Some(spar_c2.contract_id),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    let Reply::SeasonReport {
        turn_receipt: Some(r2),
        ..
    } = rep2
    else {
        panic!("expected SeasonReport on repeat way_spar, got {rep2:?}");
    };
    assert!(
        r2.way_mastery_way_id.is_none(),
        "repeat win against same Way must not re-grant first-win mastery"
    );
    let pts_end = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.tree_points)
        .unwrap_or(0);
    assert_eq!(
        pts_end, pts_mid,
        "repeat win against same Way must not add duplicate tree_points"
    );
    Ok(())
}

#[test]
fn t060_explore_guarded_cache_runs_live_fight_awards_loot_and_records_replay() -> Res {
    let gd = load_gd()?;
    let (mut host, p_id, _opp1, _opp2) = build_mission_explore_host(202602, gd)?;

    // Reject a lead belonging to a different place.
    let bad_rep = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Explore,
            count: 1,
            target_id: Some("lead:l99999:4800:1".to_owned()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    assert!(
        matches!(bad_rep, Reply::Error { ref error } if error.code == "not_at_place"),
        "expected not_at_place for foreign lead, got {bad_rep:?}"
    );

    let Reply::WorldSummary(ws) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    let guarded = ws
        .explore_leads
        .expect("explore_leads")
        .into_iter()
        .find(|l| l.kind == "guarded_cache")
        .expect("guarded_cache");

    let items_before = host.db().items_by_owner(&p_id.to_string()).len();
    let rep = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Explore,
            count: 1,
            target_id: Some(guarded.lead_id.clone()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    let Reply::SeasonReport {
        money_gap,
        turn_receipt: Some(receipt),
        ..
    } = rep
    else {
        panic!("expected SeasonReport with turn_receipt, got {rep:?}");
    };
    assert!(
        money_gap.abs() < 1e-5,
        "Formula H conservation broken: {money_gap}"
    );
    assert_eq!(
        receipt.selected_target_id.as_deref(),
        Some(guarded.lead_id.as_str())
    );
    let fid = receipt
        .fight_id
        .expect("guarded_cache explore must emit live fight_id");
    let items_after = host.db().items_by_owner(&p_id.to_string()).len();
    assert!(
        items_after > items_before,
        "winning guarded_cache encounter must award loot item(s): before={items_before}, after={items_after}"
    );
    let Reply::FightPlayback(pb) = send_view(
        &mut host,
        ViewReq::FightPlayback {
            fight_id: Some(fid.clone()),
        },
    )?
    else {
        panic!("expected FightPlayback for guarded_cache encounter");
    };
    assert_eq!(pb.fight_id, fid);
    assert!(!pb.log_rows.is_empty());
    Ok(())
}

#[test]
fn t060_event_duel_emits_live_replay_routing_for_event_dialogue_modal() -> Res {
    let gd = load_gd()?;
    let (mut host, _p_id, _opp1, _opp2) = build_mission_explore_host(202603, gd)?;

    // Seed a pending narrative event with a live `EventCheck::Combat` choice + Mercy offer on win.
    let live = LiveEvent {
        template_id: "ev_t060_ambush_duel".to_owned(),
        source: "pulse".to_owned(),
        title: "Roadside Challenge".to_owned(),
        text: "A rival bars the mountain pass.".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        choices: vec![EventChoice {
            id: "fight".to_owned(),
            label: "Draw your blade".to_owned(),
            check: EventCheck::Combat {
                enemy_id: "p2".to_owned(),
                base_prob: 0.9,
                situation: "foreseen".to_owned(),
                mercy_allowed: true,
                no_heal: false,
            },
            on_success: ChoiceOutcome {
                text: "You overpower the challenger.".to_owned(),
                effects: vec![EventEffect::OfferMercy {
                    reason: "roadside_duel".to_owned(),
                    cost_stones: 0.0,
                }],
            },
            on_failure: ChoiceOutcome::default(),
            tags: vec!["combat".to_owned()],
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    store_pending_event(host.db_mut(), &live);
    host.session_mut().pending_event = live_event_to_pending_json(&live);

    let rep = send_cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "ev_t060_ambush_duel".to_owned(),
            choice_id: "fight".to_owned(),
            use_check_talisman: None,
            prep_preset: Some("foreseen".to_owned()),
        },
    )?;
    assert!(matches!(rep, Reply::ActionAck { .. }), "got {rep:?}");

    // EventDialogueModal queries `PendingModal`: verify live fight_id + has_replay + last_duel_replay!
    let Reply::PendingModal(pm) = send_view(&mut host, ViewReq::PendingModal)? else {
        panic!("expected PendingModal");
    };
    let meta = pm
        .last_duel_replay
        .expect("PendingModalView.last_duel_replay must be emitted after event combat");
    assert_eq!(meta.source, "event_combat");
    assert_eq!(meta.opponent_id, "p2");
    assert!(meta.player_won);
    assert!(meta.fight_id.starts_with("event_combat_p1_p2_"));

    match pm.payload {
        PendingModalPayload::Mercy {
            fight_id,
            has_replay,
            opponent_id,
            ..
        } => {
            assert_eq!(opponent_id, "p2");
            assert_eq!(fight_id, meta.fight_id);
            assert_eq!(has_replay, Some(true));
        }
        other => panic!("expected Mercy modal with replay routing, got {other:?}"),
    }

    // WorldSummary also exposes the latest event duel replay metadata.
    let Reply::WorldSummary(ws) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(ws.last_event_duel_replay.as_ref(), Some(&meta));

    // Watch Duel Replay in FightScreen fetches the exact live FightPlaybackView by `meta.fight_id`!
    let Reply::FightPlayback(pb) = send_view(
        &mut host,
        ViewReq::FightPlayback {
            fight_id: Some(meta.fight_id.clone()),
        },
    )?
    else {
        panic!("expected live FightPlayback for event duel");
    };
    assert_eq!(pb.fight_id, meta.fight_id);
    assert!(
        !pb.log_rows.is_empty(),
        "event duel replay must have full live combat log rows"
    );
    Ok(())
}

fn save_ttd2_and_reload(host: &mut SimHost, gd: Arc<GameData>) -> Result<SimHost, Box<dyn Error>> {
    let Reply::SaveSnapshot { ttd2_base64, .. } = send_cmd(host, Command::SaveSnapshot)? else {
        return Err("expected Reply::SaveSnapshot".into());
    };
    let mut fresh = SimHost::new(999);
    fresh.attach_game_data(gd);
    let rep = send_cmd(
        &mut fresh,
        Command::LoadTtd2 {
            base64_bytes: ttd2_base64,
        },
    )?;
    assert!(
        !matches!(rep, Reply::Error { .. }),
        "LoadTtd2 failed: {rep:?}"
    );
    Ok(fresh)
}

#[test]
fn t073_dao_injury_decays_injured_seasons_and_ttd2_roundtrips() -> Res {
    let gd = load_gd()?;
    let (mut host, _p1, opp1, _opp2) = build_mission_explore_host(202610, Arc::clone(&gd))?;
    let empty_fatal = OrdMap::new();
    let esc = [0.25; 5];
    let base_fatal =
        preview_arc_loser_fatal_prob(host.db(), opp1, "duel", 1200, 0.25, &empty_fatal, esc);
    let base_flee = {
        let wp = WorldPullSnapshot::from_db(host.db());
        let p = host.db().people.get(opp1).expect("opp1");
        wp.score_pull(p, "flee_danger", 0.0)
    };

    assert!(inflict_dao_injury(
        host.db_mut(),
        opp1,
        0.30,
        2,
        "test_duel"
    ));
    assert!(grant_breakthrough_catalyst(
        host.db_mut(),
        opp1,
        0.12,
        10.0,
        4,
        "test_cat"
    ));
    assert_eq!(
        host.db().people.get(opp1).expect("opp1").injured_seasons,
        Some(2)
    );
    let inj_fatal =
        preview_arc_loser_fatal_prob(host.db(), opp1, "duel", 1200, 0.25, &empty_fatal, esc);
    assert!(
        inj_fatal > base_fatal + 0.03,
        "injured_seasons=Some(2) must raise fatal risk: inj={inj_fatal} vs base={base_fatal}"
    );

    let mut reloaded = save_ttd2_and_reload(&mut host, Arc::clone(&gd))?;
    let hash_after_load = reloaded.sim_hash();
    let reloaded2 = save_ttd2_and_reload(&mut reloaded, Arc::clone(&gd))?;
    assert_eq!(
        reloaded2.sim_hash(),
        hash_after_load,
        "TTD2 roundtrip must preserve sim_hash bit-identically"
    );
    let rp = reloaded.db().people.get(opp1).expect("opp1 after reload");
    assert_eq!(rp.injured_seasons, Some(2));
    assert!((read_dao_injury(rp).severity - 0.30).abs() < 1e-6);
    assert!((read_breakthrough_catalyst(rp).bonus - 0.12).abs() < 1e-6);

    // Explicit `Some(0)` must NOT be mutated to `None` (hash stability).
    let mut zero_p = rp.clone();
    zero_p.injured_seasons = Some(0);
    tick_s2_causality_modifiers(&mut zero_p);
    assert_eq!(zero_p.injured_seasons, Some(0));

    // Advance 2 S2 ticks -> dao_injury AND injured_seasons both clear back to uninjured baseline.
    let mut rng = GodotPcg32::from_seed(555);
    let _ = run_s2_people(
        reloaded.db_mut(),
        &S2Config::default(),
        1200,
        1,
        555,
        &mut rng,
    );
    assert_eq!(
        reloaded
            .db()
            .people
            .get(opp1)
            .expect("opp1")
            .injured_seasons,
        Some(1)
    );
    let _ = run_s2_people(
        reloaded.db_mut(),
        &S2Config::default(),
        1200,
        2,
        555,
        &mut rng,
    );
    let healed = reloaded.db().people.get(opp1).expect("opp1");
    assert_eq!(read_dao_injury(healed).severity, 0.0);
    assert_eq!(healed.injured_seasons, None);
    let after_fatal =
        preview_arc_loser_fatal_prob(reloaded.db(), opp1, "duel", 1200, 0.25, &empty_fatal, esc);
    assert!(
        (after_fatal - base_fatal).abs() < 1e-9,
        "fatal prob must return to uninjured baseline: after={after_fatal} vs base={base_fatal}"
    );
    let after_flee =
        WorldPullSnapshot::from_db(reloaded.db()).score_pull(healed, "flee_danger", 0.0);
    assert!(
        (after_flee - base_flee).abs() < 1e-9,
        "flee_danger pull must return to uninjured baseline: after={after_flee} vs base={base_flee}"
    );
    Ok(())
}

#[test]
fn t073_catalyst_arrival_gating_once_per_realm_reroll_and_gate_hi_bound() -> Res {
    let gd = load_gd()?;
    let mut db = WorldDb::new();
    let l_town = PlaceId::new(nz(1));
    let l_sr = PlaceId::new(nz(2));
    db.upsert_place(
        l_town,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Auction Market".to_owned(),
            region_id: Some("r1".to_owned()),
            kind: Some("city".to_owned()),
            open: Some(json!(true)),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l_sr,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Jade Secret Realm".to_owned(),
            region_id: Some("r2".to_owned()),
            kind: Some("secret_realm".to_owned()),
            open: Some(json!(true)),
            ..PlaceRecord::default()
        },
    );
    db.auctions.insert_with_id(
        AuctionId::new(nz(1)),
        AuctionRecord {
            id: "c1".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            status: "open".to_owned(),
            ..AuctionRecord::default()
        },
    );
    let make_arriver = |id: &str, dest: &str, goal_id: &str| {
        let mut p = PersonRecord {
            id: id.to_owned(),
            name: id.to_owned(),
            alive: true,
            realm_index: 1,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        };
        p.agent = Some(json!({
            "state": "traveling",
            "travel": {
                "dest_id": dest,
                "arrive_season": 4800,
                "goal_id": goal_id,
            }
        }));
        p
    };
    let pa = PersonId::new(nz(1));
    let pb = PersonId::new(nz(2));
    let pc = PersonId::new(nz(3));
    db.upsert_person(pa, make_arriver("p1", "l1", "trade_or_auction"));
    db.upsert_person(pb, make_arriver("p2", "l2", "flee_danger"));
    db.upsert_person(pc, make_arriver("p3", "l2", "explore_secret_realm"));

    let mut claims = ActorClaims::default();
    let mut ctx = TickCtx {
        year: 1200,
        season: 0,
        abs_season: 4800,
        seed: 77,
        player_id: None,
        observer_only: false,
        news: Vec::new(),
    };
    let _ = tick_s8_3_agency(
        &mut db,
        &gd,
        &mut claims,
        &AgencyConfig::default(),
        &mut ctx,
    );
    assert_eq!(
        read_breakthrough_catalyst(db.people.get(pa).expect("pa")).bonus,
        0.0,
        "trade_or_auction arrival at auction town must NOT grant secret_realm_delve catalyst"
    );
    assert_eq!(
        read_breakthrough_catalyst(db.people.get(pb).expect("pb")).bonus,
        0.0,
        "flee_danger arrival at secret_realm must NOT grant secret_realm_delve catalyst"
    );
    assert!(
        read_breakthrough_catalyst(db.people.get(pc).expect("pc")).bonus >= 0.08,
        "explore_secret_realm arrival at secret_realm MUST grant secret_realm_delve catalyst"
    );

    // Unfunded ruin delve (`total_paid == 0.0`) must NOT grant catalyst (NEW-TRAP-05).
    let mut ledgers = OrdMap::new();
    ledgers.insert(
        "ruins".to_owned(),
        json!([{"id": "ruin_empty", "place_id": "l1", "stash_acct": "", "salvage_eligible": true}]),
    );
    db.world.w_world_ledgers = Some(ledgers);
    let empty_delve = resolve_ruin_delve(
        &mut db,
        "ruin_empty",
        pa,
        None,
        100.0,
        &DynamicAgesConfig::default(),
    );
    assert!(empty_delve.ok);
    assert_eq!(empty_delve.total_paid, 0.0);
    assert_eq!(
        read_breakthrough_catalyst(db.people.get(pa).expect("pa")).bonus,
        0.0,
        "unfunded ruin delve (total_paid==0) must NOT grant breakthrough_catalyst"
    );

    // Once-per-realm `bt_fate` reroll cap.
    let set_failed_fate = |p: &mut PersonRecord, realm: i64| {
        p.realm_index = realm;
        p.bt_fate = Some(
            serde_json::from_value(json!({"realm": realm, "ok": false}))
                .expect("valid BtFateRecord"),
        );
    };
    set_failed_fate(db.people.get_mut(pa).expect("pa"), 1);
    assert!(grant_breakthrough_catalyst(
        &mut db, pa, 0.10, 10.0, 6, "first"
    ));
    assert!(
        db.people.get(pa).expect("pa").bt_fate.is_none(),
        "first catalyst at realm 1 must clear stalled non-authored bt_fate"
    );
    assert_eq!(
        db.people
            .get(pa)
            .expect("pa")
            .extras
            .get(EXTRA_BT_CATALYST_REROLL_REALM),
        Some(&json!(1))
    );
    set_failed_fate(db.people.get_mut(pa).expect("pa"), 1);
    assert!(grant_breakthrough_catalyst(
        &mut db, pa, 0.15, 10.0, 6, "second"
    ));
    assert_eq!(
        db.people
            .get(pa)
            .expect("pa")
            .bt_fate
            .as_ref()
            .and_then(|f| f.ok),
        Some(false),
        "second catalyst at the SAME realm must NOT re-clear bt_fate"
    );
    set_failed_fate(db.people.get_mut(pa).expect("pa"), 2);
    assert!(grant_breakthrough_catalyst(
        &mut db, pa, 0.15, 10.0, 6, "realm2"
    ));
    assert!(
        db.people.get(pa).expect("pa").bt_fate.is_none(),
        "catalyst after advancing to realm 2 may clear realm-2 bt_fate once"
    );

    // High-edge NA->HT NPC (realm_idx=3, hi=0.20) holding 0.25 catalyst stays <= 0.20 ceiling.
    let mut na_npc = PersonRecord {
        id: "p99".to_owned(),
        name: "NA Elder".to_owned(),
        alive: true,
        realm_index: 3,
        sect_rank: Some("tong_chu".to_owned()),
        background: Some(json!("rich_family")),
        perks: vec![json!("p_a"), json!("p_b"), json!("p_c")],
        ..PersonRecord::default()
    };
    na_npc.extras.insert(
        EXTRA_BREAKTHROUGH_CATALYST.to_owned(),
        json!({"bonus": 0.25, "cult_pct": 15.0, "seasons_left": 10, "source": "test"}),
    );
    let step_p = npc_bt_step_chance(
        &db,
        &na_npc,
        Some(&gd),
        BtStepCtx {
            realm_idx: 3,
            snap_tc: 40,
            snap_kd: 15,
            snap_na: 6,
            snap_ht: 0,
            apply_live_macro: false,
            bt_mult: 1.0,
        },
    );
    assert!(
        step_p <= 0.20 + 1e-9,
        "NA->HT step chance with 0.25 catalyst must NEVER pierce hi=0.20 cap: got {step_p}"
    );
    Ok(())
}

#[test]
fn t073_tier2_hotspot_retains_calm_base_weight() -> Res {
    let gd = load_gd()?;
    let ag_cfg = agency_config_from_game_data(&gd);
    let mut db = WorldDb::new();
    db.upsert_place(
        PlaceId::new(nz(1)),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Quiet Valley".to_owned(),
            region_id: Some("r1".to_owned()),
            open: Some(json!(true)),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        PlaceId::new(nz(2)),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Secret Realm".to_owned(),
            region_id: Some("r2".to_owned()),
            kind: Some("secret_realm".to_owned()),
            open: Some(json!(true)),
            ..PlaceRecord::default()
        },
    );
    let calm_npc = PersonRecord {
        id: "p1".to_owned(),
        alive: true,
        realm_index: 1,
        location_id: Some("l1".to_owned()),
        ..PersonRecord::default()
    };
    let hot_npc = PersonRecord {
        id: "p2".to_owned(),
        alive: true,
        realm_index: 1,
        location_id: Some("l2".to_owned()),
        ..PersonRecord::default()
    };
    db.upsert_person(PersonId::new(nz(1)), calm_npc.clone());
    db.upsert_person(PersonId::new(nz(2)), hot_npc.clone());
    let wp = WorldPullSnapshot::from_db(&db);
    assert!(!wp.is_near_hotspot(&calm_npc));
    assert!(wp.is_near_hotspot(&hot_npc));

    let t2_calm = score_ambitions_with_context(
        &calm_npc,
        2,
        4800,
        &ag_cfg.ambitions,
        100.0,
        false,
        AmbitionWorldContext {
            tie_mask: 0,
            world_pull: Some(&wp),
        },
    )
    .get(GOAL_CULTIVATE_DILIGENTLY)
    .copied()
    .unwrap_or(0.0);
    let t2_hot = score_ambitions_with_context(
        &hot_npc,
        2,
        4800,
        &ag_cfg.ambitions,
        100.0,
        false,
        AmbitionWorldContext {
            tie_mask: 0,
            world_pull: Some(&wp),
        },
    )
    .get(GOAL_CULTIVATE_DILIGENTLY)
    .copied()
    .unwrap_or(0.0);
    let t1_hot = score_ambitions_with_context(
        &hot_npc,
        1,
        4800,
        &ag_cfg.ambitions,
        100.0,
        false,
        AmbitionWorldContext {
            tie_mask: 0,
            world_pull: Some(&wp),
        },
    )
    .get(GOAL_CULTIVATE_DILIGENTLY)
    .copied()
    .unwrap_or(0.0);

    assert!(
        (t2_hot - t2_calm).abs() < 1e-6,
        "Tier-2 hotspot NPC must keep calm_base_weight (7.5): t2_hot={t2_hot}, t2_calm={t2_calm}"
    );
    assert!(
        t1_hot < t2_hot * 0.65,
        "Tier-1 hotspot NPC must drop to hotspot_base_weight (4.0) vs Tier-2: t1_hot={t1_hot}, t2_hot={t2_hot}"
    );
    Ok(())
}

#[test]
fn t060_way_mastery_credits_levelup_tree_points_and_caps_preview_at_12_ways() -> Res {
    let gd = load_gd()?;
    let (mut host, p_id, _opp1, _opp2) = build_mission_explore_host(202611, Arc::clone(&gd))?;
    // Position player right below next level threshold so insight (+36) crosses a level boundary.
    let insight = 12.0 * (1.0 + 2.0);
    let expected_lv_pts = {
        let p = host.db_mut().people.get_mut(p_id).expect("p1");
        p.realm_index = 2;
        p.stage = 0;
        p.level = 50;
        p.level_peak = 50;
        let mut lo = 0.0_f64;
        let mut hi = 50_000.0_f64;
        for _ in 0..32 {
            let mid = 0.5 * (lo + hi);
            p.tu_vi = mid;
            let probe = sim_rules::cultivation::rules::tu_vi_step_plan(p, &gd, 1.0);
            if probe.levels_gained >= 1 {
                hi = mid;
            } else {
                lo = mid;
            }
        }
        p.tu_vi = (hi - 1.0).max(0.0);
        let plan = sim_rules::cultivation::rules::tu_vi_step_plan(p, &gd, insight);
        assert!(
            plan.tree_points_gained >= 1,
            "fixture must cross a level boundary: plan={plan:?}"
        );
        plan.tree_points_gained
    };
    let pts_before = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.tree_points)
        .unwrap_or(0);

    let Reply::WorldSummary(ws) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    let spar_c = ws
        .mission_contracts
        .expect("contracts")
        .into_iter()
        .find(|c| c.kind == "way_spar")
        .expect("way_spar");
    let rep = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: Some(spar_c.contract_id),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    let Reply::SeasonReport {
        turn_receipt: Some(receipt),
        ..
    } = rep
    else {
        panic!("expected SeasonReport, got {rep:?}");
    };
    assert_eq!(receipt.way_mastery_way_id.as_deref(), Some("kiem_dao"));
    let pts_after = host
        .db()
        .people
        .get(p_id)
        .and_then(|p| p.tree_points)
        .unwrap_or(0);
    assert_eq!(
        pts_after,
        pts_before + 1 + expected_lv_pts,
        "must credit BOTH +1 Way mastery AND +{expected_lv_pts} level-up tree points"
    );

    // Pre-populate 12 claimed Ways -> 13th unclaimed Way (`hoa_dao`) must advertise false.
    let twelve: Vec<String> = (0..12).map(|i| format!("way_cap_{i}")).collect();
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.extras
            .insert("spar_way_mastery_wins".to_owned(), json!(twelve));
    }
    let Reply::WorldSummary(ws_cap) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    for c in ws_cap.mission_contracts.unwrap_or_default() {
        assert!(
            !c.first_win_way_mastery_bonus,
            "at 12 claimed Ways, contract {} must not advertise first_win bonus",
            c.contract_id
        );
    }
    for l in ws_cap.explore_leads.unwrap_or_default() {
        assert!(
            !l.first_win_way_mastery_bonus,
            "at 12 claimed Ways, lead {} must not advertise first_win bonus",
            l.lead_id
        );
    }
    Ok(())
}

#[test]
fn t060_guarded_cache_blocks_no_adversary_allies_loss_and_persists_cooldown_across_ttd2() -> Res {
    let gd = load_gd()?;
    let (mut host, p_id, _opp1, _opp2) = build_mission_explore_host(202612, Arc::clone(&gd))?;

    // 1. Bind `p3` (`opp2`) as Dao Lu spouse (`p2` is already same-sect `s1`) -> NO hostile foes!
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.spouse_id = Some("p3".to_owned());
    }
    host.db_mut().upsert_tie(
        TieId::new(nz(1)),
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p3".to_owned(),
            pin: Some(json!({"dao_lu": true})),
            ..TieRecord::default()
        },
    );
    let Reply::WorldSummary(ws_allies) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    assert!(
        !ws_allies
            .explore_leads
            .unwrap_or_default()
            .iter()
            .any(|l| l.kind == "guarded_cache"),
        "guarded_cache must be omitted when only sectmates & close ties exist"
    );
    assert!(
        !ws_allies
            .mission_contracts
            .unwrap_or_default()
            .iter()
            .any(|c| c.kind == "rogue_hunt"),
        "rogue_hunt must be omitted when only sectmates & close ties exist"
    );
    let items_before = host.db().items_by_owner("p1").len();
    let lt_before = host.db().ledger.balance(&Holder::Player);
    let forged = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Explore,
            count: 1,
            target_id: Some("lead:l1:4800:1".to_owned()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    match forged {
        Reply::Error { error } => assert_eq!(error.code, "invalid_lead"),
        other => panic!("forged unavailable guarded_cache must return invalid_lead, got {other:?}"),
    }
    assert_eq!(host.db().items_by_owner("p1").len(), items_before);
    assert!((host.db().ledger.balance(&Holder::Player) - lt_before).abs() < 1e-6);

    // 2. Make `p3` an overpowering hostile guardian (realm+1) -> player loses, gets 0 loot & injured.
    let (mut host_loss, p_id_l, _o1, opp_boss) =
        build_mission_explore_host(202613, Arc::clone(&gd))?;
    if let Some(p) = host_loss.db_mut().people.get_mut(p_id_l) {
        p.realm_index = 1;
        p.stage = 0;
        p.level = 10;
        p.vitality = 0.65;
        p.power = Some(40.0);
    }
    if let Some(b) = host_loss.db_mut().people.get_mut(opp_boss) {
        b.realm_index = 2;
        b.stage = 3;
        b.level = 90;
        b.level_peak = 90;
        b.vitality = 1.0;
        b.power = Some(5_000.0);
    }
    let Reply::WorldSummary(ws_loss) = send_view(&mut host_loss, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    let g_loss = ws_loss
        .explore_leads
        .expect("leads")
        .into_iter()
        .find(|l| l.kind == "guarded_cache")
        .expect("guarded_cache against boss");
    let items_l0 = host_loss.db().items_by_owner("p1").len();
    let lt_l0 = host_loss.db().ledger.balance(&Holder::Player);
    let rep_loss = send_cmd(
        &mut host_loss,
        Command::RunTurnVerb {
            verb: TurnVerb::Explore,
            count: 1,
            target_id: Some(g_loss.lead_id),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    let Reply::SeasonReport {
        turn_receipt: Some(rec_loss),
        ..
    } = rep_loss
    else {
        panic!("expected SeasonReport on guarded_cache loss, got {rep_loss:?}");
    };
    assert!(rec_loss.fight_id.is_some());
    assert_eq!(
        host_loss.db().items_by_owner("p1").len(),
        items_l0,
        "losing guarded_cache must award 0 items"
    );
    assert!(
        (host_loss.db().ledger.balance(&Holder::Player) - lt_l0).abs() < 1e-6,
        "losing guarded_cache must award 0 LT"
    );
    assert!(
        host_loss.db().people.get(p_id_l).expect("p1").vitality < 0.90,
        "losing guarded_cache must apply pending injury"
    );

    // 3. Winning guarded_cache grants loot once, persists cooldown across TTD2, hides lead next season.
    let (mut host_win, p_id_w, _o1w, _o2w) = build_mission_explore_host(202614, Arc::clone(&gd))?;
    let Reply::WorldSummary(ws_w) = send_view(&mut host_win, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    let g_win = ws_w
        .explore_leads
        .expect("leads")
        .into_iter()
        .find(|l| l.kind == "guarded_cache")
        .expect("guarded_cache");
    let items_w0 = host_win.db().items_by_owner("p1").len();
    let rep_win = send_cmd(
        &mut host_win,
        Command::RunTurnVerb {
            verb: TurnVerb::Explore,
            count: 1,
            target_id: Some(g_win.lead_id),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    assert!(matches!(rep_win, Reply::SeasonReport { .. }));
    assert!(host_win.db().items_by_owner("p1").len() > items_w0);
    assert!(
        host_win
            .db()
            .people
            .get(p_id_w)
            .expect("p1")
            .extras
            .contains_key("guarded_cache_cooldowns")
    );

    let mut reloaded = save_ttd2_and_reload(&mut host_win, Arc::clone(&gd))?;
    reloaded.session_mut().pending_event = Value::Null;
    let Reply::WorldSummary(ws_next) = send_view(&mut reloaded, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    assert!(
        !ws_next
            .explore_leads
            .unwrap_or_default()
            .iter()
            .any(|l| l.kind == "guarded_cache"),
        "guarded_cache must be hidden during cooldown after TTD2 reload"
    );
    let next_abs = i64::from(ws_next.year) * 4 + i64::from(ws_next.season);
    let forged_cd = send_cmd(
        &mut reloaded,
        Command::RunTurnVerb {
            verb: TurnVerb::Explore,
            count: 1,
            target_id: Some(format!("lead:l1:{next_abs}:1")),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    match forged_cd {
        Reply::Error { error } => assert_eq!(error.code, "invalid_lead"),
        other => panic!("forged cache lead during cooldown must fail invalid_lead, got {other:?}"),
    }
    Ok(())
}

#[test]
fn t060_focus_rollover_executes_selected_lead_and_contract_and_rejects_malformed_targets() -> Res {
    let gd = load_gd()?;
    let (mut host, p_id, _opp1, _opp2) = build_mission_explore_host(202615, Arc::clone(&gd))?;
    host.session_mut()
        .retreat_wake_prefs
        .insert("focus_rollover_next_season".to_owned(), true);

    // 1. Focus rollover with selected `guarded_cache` lead succeeds & runs live fight + loot.
    let Reply::WorldSummary(ws1) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    let guarded = ws1
        .explore_leads
        .expect("leads")
        .into_iter()
        .find(|l| l.kind == "guarded_cache")
        .expect("guarded_cache");
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.season_time_used = Some(0.5);
    }
    host.session_mut().season_time_used = 0.5;
    let items_before = host.db().items_by_owner("p1").len();
    let rep_exp = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Explore,
            count: 1,
            target_id: Some(guarded.lead_id),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    let Reply::SeasonReport {
        turn_receipt: Some(rec_exp),
        ..
    } = rep_exp
    else {
        let p3_dbg = host.db().people.get(_opp2).map(|p| {
            (
                p.alive,
                p.sect_id.clone(),
                p.location_id.clone(),
                p.realm_index,
            )
        });
        let p1_dbg = host
            .db()
            .people
            .get(p_id)
            .map(|p| (p.alive, p.sect_id.clone(), p.realm_index));
        panic!(
            "focus-rollover Explore lead must succeed, got {rep_exp:?}; p1={p1_dbg:?}, p3={p3_dbg:?}"
        );
    };
    assert!(
        rec_exp.fight_id.is_some(),
        "focus-rollover guarded_cache must execute live guard fight"
    );
    assert!(host.db().items_by_owner("p1").len() > items_before);

    // 2. Focus rollover with selected `way_spar` contract runs live spar (NOT fallback sect_escort).
    let (mut host2, p_id2, _, _) = build_mission_explore_host(202616, Arc::clone(&gd))?;
    host2
        .session_mut()
        .retreat_wake_prefs
        .insert("focus_rollover_next_season".to_owned(), true);
    let Reply::WorldSummary(ws2) = send_view(&mut host2, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    let way_spar = ws2
        .mission_contracts
        .expect("contracts")
        .into_iter()
        .find(|c| c.kind == "way_spar")
        .expect("way_spar");
    if let Some(p) = host2.db_mut().people.get_mut(p_id2) {
        p.season_time_used = Some(0.5);
    }
    host2.session_mut().season_time_used = 0.5;
    let rep_mis = send_cmd(
        &mut host2,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: Some(way_spar.contract_id),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    let Reply::SeasonReport {
        turn_receipt: Some(rec_mis),
        ..
    } = rep_mis
    else {
        panic!("focus-rollover Mission way_spar must succeed, got {rep_mis:?}");
    };
    assert!(
        rec_mis.fight_id.is_some(),
        "focus-rollover way_spar must run live spar, got {rec_mis:?}"
    );
    assert_eq!(rec_mis.way_mastery_way_id.as_deref(), Some("kiem_dao"));

    // 3. Malformed / wrong-place / invalid-slot targets return exact error codes with 0 seasons elapsed.
    host.session_mut().pending_event = json!({});
    let Reply::WorldSummary(ws3) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    let cur_abs = i64::from(ws3.year) * 4 + i64::from(ws3.season);
    for (verb, tid, want_code) in [
        (
            TurnVerb::Mission,
            format!("contract:l999:{cur_abs}:1"),
            "not_at_place",
        ),
        (
            TurnVerb::Mission,
            format!("contract:l1:{cur_abs}:9"),
            "invalid_contract",
        ),
        (TurnVerb::Mission, "bogus".to_owned(), "invalid_contract"),
        (
            TurnVerb::Explore,
            format!("lead:l1:{cur_abs}:9"),
            "invalid_lead",
        ),
    ] {
        let rep = send_cmd(
            &mut host,
            Command::RunTurnVerb {
                verb,
                count: 1,
                target_id: Some(tid.clone()),
                route_posture: None,
                travel_talismans: None,
                manual_material_ids: None,
                catalyst_id: None,
            },
        )?;
        match rep {
            Reply::Error { error } => assert_eq!(
                error.code, want_code,
                "target '{tid}' expected error '{want_code}', got '{}'",
                error.code
            ),
            other => panic!("target '{tid}' must return error '{want_code}', got {other:?}"),
        }
    }
    let Reply::WorldSummary(ws4) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(
        (ws4.year, ws4.season),
        (ws3.year, ws3.season),
        "rejected targets must advance 0 seasons"
    );
    Ok(())
}

#[test]
fn t060_replay_routing_zero_404_after_ttd2_reload_and_no_post_mercy_event_leak() -> Res {
    let gd = load_gd()?;
    let (mut host, _p_id, _opp1, _opp2) = build_mission_explore_host(202616, Arc::clone(&gd))?;
    let live = LiveEvent {
        template_id: "ev_t060_reload_duel".to_owned(),
        source: "pulse".to_owned(),
        title: "Pass Ambush".to_owned(),
        text: "A foe challenges you.".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        choices: vec![EventChoice {
            id: "fight".to_owned(),
            label: "Fight".to_owned(),
            check: EventCheck::Combat {
                enemy_id: "p2".to_owned(),
                base_prob: 0.9,
                situation: "foreseen".to_owned(),
                mercy_allowed: true,
                no_heal: false,
            },
            on_success: ChoiceOutcome {
                text: "Victory.".to_owned(),
                effects: vec![EventEffect::OfferMercy {
                    reason: "ambush".to_owned(),
                    cost_stones: 0.0,
                }],
            },
            on_failure: ChoiceOutcome::default(),
            tags: vec!["combat".to_owned()],
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    store_pending_event(host.db_mut(), &live);
    host.session_mut().pending_event = live_event_to_pending_json(&live);
    let rep = send_cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "ev_t060_reload_duel".to_owned(),
            choice_id: "fight".to_owned(),
            use_check_talisman: None,
            prep_preset: Some("foreseen".to_owned()),
        },
    )?;
    assert!(matches!(rep, Reply::ActionAck { .. }));

    let Reply::PendingModal(pm_live) = send_view(&mut host, ViewReq::PendingModal)? else {
        panic!("expected PendingModal");
    };
    let live_fid = pm_live
        .last_duel_replay
        .as_ref()
        .expect("live replay metadata")
        .fight_id
        .clone();
    assert!(matches!(
        pm_live.payload,
        PendingModalPayload::Mercy {
            has_replay: Some(true),
            ..
        }
    ));

    // Save/load TTD2: transient replay cache is cleared -> ZERO stale 404 replay links!
    let mut reloaded = save_ttd2_and_reload(&mut host, Arc::clone(&gd))?;
    let Reply::PendingModal(pm_rel) = send_view(&mut reloaded, ViewReq::PendingModal)? else {
        panic!("expected PendingModal after reload");
    };
    assert!(
        pm_rel.last_duel_replay.is_none(),
        "reloaded PendingModal must hide evicted last_duel_replay"
    );
    match pm_rel.payload {
        PendingModalPayload::Mercy { has_replay, .. } => {
            assert_eq!(
                has_replay,
                Some(false),
                "Mercy modal after TTD2 reload must set has_replay=Some(false)"
            );
        }
        other => panic!("expected Mercy modal after reload, got {other:?}"),
    }
    let Reply::WorldSummary(ws_rel) = send_view(&mut reloaded, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary after reload");
    };
    assert!(
        ws_rel.last_event_duel_replay.is_none(),
        "WorldSummary after TTD2 reload must hide evicted last_event_duel_replay"
    );

    // Chained post-duel event with stamped `last_duel_fight_id`: live before reload, None after!
    let _ = send_cmd(
        &mut host,
        Command::ChooseMercy {
            fight_id: live_fid.clone(),
            action: "spare".to_owned(),
        },
    )?;
    let peaceful = LiveEvent {
        template_id: "ev_peaceful_tea".to_owned(),
        source: "pulse".to_owned(),
        title: "Tea Pavilion".to_owned(),
        text: "A quiet cup of spirit tea.".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        choices: vec![EventChoice {
            id: "drink".to_owned(),
            label: "Drink".to_owned(),
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    host.session_mut().pending_event = live_event_to_pending_json(&peaceful);
    let Reply::PendingModal(pm_peace) = send_view(&mut host, ViewReq::PendingModal)? else {
        panic!("expected peaceful PendingModal");
    };
    assert!(
        pm_peace.last_duel_replay.is_none(),
        "unrelated peaceful event must NOT inherit historical last_duel_replay"
    );
    match pm_peace.payload {
        PendingModalPayload::Event {
            last_duel_fight_id, ..
        } => assert!(
            last_duel_fight_id.is_none(),
            "unrelated peaceful event must NOT inherit historical last_duel_fight_id"
        ),
        other => panic!("expected Event payload, got {other:?}"),
    }

    // Now explicitly stamp `last_duel_fight_id` onto a chained post-duel event.
    if let Some(obj) = host.session_mut().pending_event.as_object_mut() {
        obj.insert("last_duel_fight_id".to_owned(), json!(live_fid.clone()));
    }
    let Reply::PendingModal(pm_chain_live) = send_view(&mut host, ViewReq::PendingModal)? else {
        panic!("expected chained PendingModal");
    };
    assert_eq!(
        pm_chain_live
            .last_duel_replay
            .as_ref()
            .map(|m| m.fight_id.as_str()),
        Some(live_fid.as_str())
    );
    let mut rel_chain = save_ttd2_and_reload(&mut host, Arc::clone(&gd))?;
    let Reply::PendingModal(pm_chain_rel) = send_view(&mut rel_chain, ViewReq::PendingModal)?
    else {
        panic!("expected chained PendingModal after reload");
    };
    assert!(pm_chain_rel.last_duel_replay.is_none());
    match pm_chain_rel.payload {
        PendingModalPayload::Event {
            last_duel_fight_id, ..
        } => assert!(
            last_duel_fight_id.is_none(),
            "chained event last_duel_fight_id must clear to None after TTD2 reload (zero 404)"
        ),
        other => panic!("expected Event payload, got {other:?}"),
    }

    // Observer mode must hide `last_event_duel_replay` on WorldSummary.
    host.session_mut().pending_event = Value::Null;
    let obs_rep = send_cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: false,
        },
    )?;
    assert!(
        !matches!(obs_rep, Reply::Error { .. }),
        "SetObserverMode must succeed: {obs_rep:?}"
    );
    let Reply::WorldSummary(ws_obs) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected observer WorldSummary");
    };
    assert!(
        ws_obs.last_event_duel_replay.is_none(),
        "observer_mode must suppress last_event_duel_replay"
    );
    Ok(())
}

#[test]
fn t060_mission_combat_defeat_rejects_payout_consumes_cap_and_hides_contracts_at_cap() -> Res {
    let gd = load_gd()?;
    let (mut host, p_id, _opp1, opp_boss) = build_mission_explore_host(202617, Arc::clone(&gd))?;
    // Make player weak and hostile rogue `p3` overpowering so `rogue_hunt` loses.
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.realm_index = 1;
        p.stage = 0;
        p.level = 10;
        p.vitality = 0.65;
        p.power = Some(40.0);
    }
    if let Some(b) = host.db_mut().people.get_mut(opp_boss) {
        b.realm_index = 2;
        b.stage = 3;
        b.level = 90;
        b.level_peak = 90;
        b.vitality = 1.0;
        b.power = Some(5_000.0);
    }
    let Reply::WorldSummary(ws0) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    let rogue_c = ws0
        .mission_contracts
        .expect("contracts")
        .into_iter()
        .find(|c| c.kind == "rogue_hunt")
        .expect("rogue_hunt");
    let lt_before = host.db().ledger.balance(&Holder::Player);
    let st_key = sim_world::sects::members::standing_key(SectId::new(nz(1)), p_id);
    let st_before = host
        .db()
        .standing
        .get(&st_key)
        .map_or((0.0_f64, 0.0_f64), |s| (s.standing, s.contribution));

    let rep = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: Some(rogue_c.contract_id),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    let Reply::SeasonReport {
        money_gap,
        turn_receipt: Some(rec),
        ..
    } = rep
    else {
        panic!("rogue_hunt defeat must still step season cleanly (not no_step), got {rep:?}");
    };
    assert!(money_gap.abs() < 1e-5);
    assert!(rec.fight_id.is_some());
    assert!(
        (host.db().ledger.balance(&Holder::Player) - lt_before).abs() < 1e-6,
        "combat mission defeat must pay 0 LT"
    );
    let st_after = host
        .db()
        .standing
        .get(&st_key)
        .map_or((0.0_f64, 0.0_f64), |s| (s.standing, s.contribution));
    assert!(
        (st_after.0 - st_before.0).abs() < 1e-6 && (st_after.1 - st_before.1).abs() < 1e-6,
        "combat mission defeat must grant 0 standing & 0 contrib: before={st_before:?}, after={st_after:?}"
    );
    assert_eq!(
        host.db()
            .people
            .get(p_id)
            .expect("p1")
            .extras
            .get("mission_count_year")
            .and_then(Value::as_i64),
        Some(1),
        "combat mission defeat must consume annual mission cap"
    );
    assert!(
        host.db().people.get(p_id).expect("p1").vitality < 0.90,
        "rogue_hunt defeat must apply pending vitality injury"
    );

    // Reach annual mission cap -> `WorldSummary.mission_contracts` must hide (`None`).
    let max_per_year = gd
        .session_actions
        .sections
        .get("mission")
        .and_then(|m| m.get("max_per_year"))
        .and_then(sim_data::DataVal::as_i64)
        .unwrap_or(4);
    let cur_year = host.session().year;
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.extras.insert("mission_year".to_owned(), json!(cur_year));
        p.extras
            .insert("mission_count_year".to_owned(), json!(max_per_year));
    }
    let Reply::WorldSummary(ws_cap) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    assert!(
        ws_cap.mission_contracts.is_none(),
        "mission_contracts must be None when annual mission cap is reached"
    );

    // Exhausted ruin (`salvage_eligible: false`, empty stash) must NOT surface `ruin_delve`.
    let mut ledgers = OrdMap::new();
    ledgers.insert(
        "ruins".to_owned(),
        json!([{"id": "ruin_dead", "place_id": "l1", "stash_acct": "", "salvage_eligible": false}]),
    );
    host.db_mut().world.w_world_ledgers = Some(ledgers);
    let Reply::WorldSummary(ws_ruin) = send_view(&mut host, ViewReq::WorldSummary)? else {
        panic!("expected WorldSummary");
    };
    assert!(
        !ws_ruin
            .explore_leads
            .unwrap_or_default()
            .iter()
            .any(|l| l.kind == "ruin_delve"),
        "exhausted ruin (salvage_eligible=false, empty stash) must NOT surface ruin_delve"
    );
    Ok(())
}
