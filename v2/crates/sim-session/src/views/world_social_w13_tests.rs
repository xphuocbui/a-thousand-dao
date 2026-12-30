//! Wave 13 Sub-Lane `5C` unit regression tests (Cluster A Part 2: Relationships `co_residing` &
//! `debt_strength`, Wave 12 collections, Sect vassals & seasonal treasury shop, `C-08`/`C-09`/`C-11`
//! producers).

use serde_json::json;
use sim_api::{Reply, ViewReq};
use sim_core::{ItemId, OrdMap, RegionId, TieId};
use sim_data::{
    ItemRecord, PersonTechDefRecord, PersonTechRecord, QuestRecord, RegionRecord, StandingRecord,
    TieRecord,
};
use sim_state::{Holder, MoneyCause, SessionState, WorldDb};

use super::world_map_w13_tests::{mk_person, mk_place, mk_sect, shared_game_data};
use crate::SimHost;
use crate::views::character::build_character_detail;
use crate::views::craft_abode::{
    build_barter_detail_for, build_economy_detail, build_place_detail,
};
use crate::views::observer_god::{
    ObserverDashboardParams, build_observer_dashboard, build_world_legends,
};
use crate::views::story::{build_quests_state_for, build_relationships_with_data};
use crate::views::world::build_sect_detail_with_data;

/// `RC5C-P0-07` + `IC-06`: `co_residing` requires active `dao_lu`/`spouse` pin AND `co_residing_with`
/// (never raw town colocation).
#[test]
fn co_residing_requires_dao_lu_and_co_residing_with_flag() {
    let mut db = WorldDb::default();
    let (p1_id, mut p1) = mk_person(1, "Player");
    p1.is_player = true;
    p1.location_id = Some("l1".to_owned());
    p1.home_id = Some("l1".to_owned());
    let (p2_id, mut p2) = mk_person(2, "Neighbor");
    p2.location_id = Some("l1".to_owned());
    p2.home_id = Some("l1".to_owned());
    let (p3_id, mut p3) = mk_person(3, "Spouse");
    p3.location_id = Some("l1".to_owned());
    p3.spouse_id = Some("p1".to_owned());
    p1.spouse_id = Some("p3".to_owned());
    db.upsert_person(p1_id, p1);
    db.upsert_person(p2_id, p2);
    db.upsert_person(p3_id, p3);

    db.upsert_tie(
        TieId::from_u32(1).expect("t1"),
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            ..TieRecord::default()
        },
    );

    db.upsert_tie(
        TieId::from_u32(2).expect("t2"),
        TieRecord {
            id: "t2".to_owned(),
            a: "p1".to_owned(),
            b: "p3".to_owned(),
            pin: Some(json!({ "dao_lu": true })),
            ..TieRecord::default()
        },
    );

    let session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };

    let rels_before = build_relationships_with_data(None, &session, &db, None);
    assert!(
        !rels_before
            .ties
            .iter()
            .find(|t| t.target_id == "p2")
            .expect("t_p2")
            .co_residing
    );
    assert!(
        !rels_before
            .ties
            .iter()
            .find(|t| t.target_id == "p3")
            .expect("t_p3")
            .co_residing
    );

    if let Some(sp) = db.people.get_mut(p3_id) {
        sp.extras.insert("co_residing_with".to_owned(), json!("p1"));
    }
    let rels_after = build_relationships_with_data(None, &session, &db, None);
    assert!(
        rels_after
            .ties
            .iter()
            .find(|t| t.target_id == "p3")
            .expect("t_p3")
            .co_residing
    );
    assert!(
        !rels_after
            .ties
            .iter()
            .find(|t| t.target_id == "p2")
            .expect("t_p2")
            .co_residing
    );

    if let Some(sp) = db.people.get_mut(p3_id) {
        sp.extras.shift_remove("co_residing_with");
    }
    let rels_sep = build_relationships_with_data(None, &session, &db, None);
    assert!(
        !rels_sep
            .ties
            .iter()
            .find(|t| t.target_id == "p3")
            .expect("t_p3")
            .co_residing
    );
}

/// `RC5C-P1-01` + `IC-05`: All 5 Wave 12 collections populated (`known_manuals`, `peers`,
/// `sect_treasuries`, `WorldLegendsView.wars`, `WorldLegendsView.relics`).
#[test]
fn wave12_collection_dtos_populated_from_world_db() {
    let mut db = WorldDb::default();
    let (s1_id, s1) = mk_sect(1, "thien_xu", "Thien Xu");
    let (s2_id, s2) = mk_sect(2, "tung_dao", "Tung Dao");
    db.sects.insert(s1_id, s1);
    db.sects.insert(s2_id, s2);
    let _ = db.ledger.mint(
        &Holder::Sect(s1_id),
        9000.0,
        &MoneyCause::Custom("test".to_owned()),
    );

    let (p1_id, mut p1) = mk_person(1, "Hero");
    p1.is_player = true;
    p1.location_id = Some("l1".to_owned());
    let tech = PersonTechRecord {
        id: Some("tech_kim_1".to_owned()),
        layer: Some(2),
        def: Some(std::sync::Arc::new(PersonTechDefRecord {
            tech_id: "tech_kim_1".to_owned(),
            name: "Golden Sword Art".to_owned(),
            ..PersonTechDefRecord::default()
        })),
        ..PersonTechRecord::default()
    };
    p1.techniques.insert("tech_kim_1".to_owned(), tech);
    db.upsert_person(p1_id, p1);

    let (p2_id, mut p2) = mk_person(2, "Peer Merchant");
    p2.location_id = Some("l1".to_owned());
    db.upsert_person(p2_id, p2);

    let mut wars_map = OrdMap::new();
    wars_map.insert(
        "wars".to_owned(),
        json!([{ "id": "w1", "a": "s1", "d": "s2", "status": "active", "start_year": 1201 }]),
    );
    db.world.w_wars = Some(wars_map);

    let iid = ItemId::from_u32(10).expect("i10");
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            name: Some("Heavenly Mirror".to_owned()),
            named: Some("heavenly_mirror".to_owned()),
            unique: Some(true),
            grade: Some(4),
            owner_id: Some("p1".to_owned()),
            ..ItemRecord::default()
        },
    );

    let session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };

    let ch = build_character_detail(None, &session, &db, None).expect("char view");
    assert!(!ch.known_manuals.is_empty());

    let barter = build_barter_detail_for(None, &session, &db);
    assert!(!barter.peers.is_empty());
    assert_eq!(barter.peers[0].person_id, "p2");

    let econ = build_economy_detail(&db);
    assert!(!econ.sect_treasuries.is_empty());
    assert_eq!(econ.sect_treasuries[0].sect_id, "s1");

    let legends = build_world_legends(1205, "en", &db);
    assert!(!legends.wars.is_empty());
    assert_eq!(legends.wars[0].war_id, "w1");
    assert!(!legends.relics.is_empty());
    assert_eq!(legends.relics[0].relic_id, "i10");
}

/// `RC5C-P1-09` + `C-03`: `TieRowDto.debt_lt` is currency LT ONLY; `debt_strength` carries `0..=100` favour strength.
#[test]
fn tie_row_dto_separates_currency_debt_lt_from_debt_strength() {
    let mut db = WorldDb::default();
    let (p1_id, p1) = mk_person(1, "Player");
    let (p2_id, p2) = mk_person(2, "Favour Friend");
    let (p3_id, p3) = mk_person(3, "Loan Friend");
    db.upsert_person(p1_id, p1);
    db.upsert_person(p2_id, p2);
    db.upsert_person(p3_id, p3);

    db.upsert_tie(
        TieId::from_u32(1).expect("t1"),
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            debt: Some(json!({ "debtor": "p1", "creditor": "p2", "s": 6000, "set": 0 })),
            ..TieRecord::default()
        },
    );

    db.upsert_tie(
        TieId::from_u32(2).expect("t2"),
        TieRecord {
            id: "t2".to_owned(),
            a: "p1".to_owned(),
            b: "p3".to_owned(),
            debt: Some(
                json!({ "debtor": "p1", "creditor": "p3", "amount_lt": 250.0, "s": 4000, "set": 0 }),
            ),
            ..TieRecord::default()
        },
    );

    let session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    let rels = build_relationships_with_data(None, &session, &db, None);
    let r_fav = rels.ties.iter().find(|t| t.target_id == "p2").expect("p2");
    assert!((r_fav.debt_lt - 0.0).abs() < 1e-6);
    assert!((r_fav.debt_strength - 60.0).abs() < 1e-6);

    let r_loan = rels.ties.iter().find(|t| t.target_id == "p3").expect("p3");
    assert!((r_loan.debt_lt - 250.0).abs() < 1e-6);
    assert!((r_loan.debt_strength - 40.0).abs() < 1e-6);
}

/// `RC5C-P1-10` + `C-06`: `SectView` lists vassals (`is_vassal`, `sect_key`), `player_expelled`,
/// and seasonal `treasury_shop` stock via `treasury_stock_for` excluding bound/reserved items.
#[test]
fn sect_view_lists_vassals_keys_expelled_and_seasonal_treasury_shop() {
    let gd = shared_game_data();
    let mut db = WorldDb::default();
    let (s1_id, mut s1) = mk_sect(1, "thien_xu", "Thien Xu");
    s1.hq_place_id = Some("l1".to_owned());
    let (s2_id, mut s2) = mk_sect(2, "vassal_clan", "Vassal Clan");
    s2.lord_id = Some("s1".to_owned());
    s2.kind = Some("minor".to_owned());
    db.sects.insert(s1_id, s1);
    db.sects.insert(s2_id, s2);

    let (p1_id, p1) = mk_person(1, "Exiled Disciple");
    db.upsert_person(p1_id, p1);
    let mut st = StandingRecord::default();
    st.extras
        .insert("expelled_from_sect".to_owned(), json!(true));
    db.standing.insert("p1:s1".to_owned(), st);

    let iid = ItemId::from_u32(5).expect("i5");
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some("sect:s1".to_owned()),
            bound: Some(true),
            name: Some("Bound Secret".to_owned()),
            ..ItemRecord::default()
        },
    );

    let session = SessionState {
        player_id: "p1".to_owned(),
        year: 1200,
        ..SessionState::default()
    };

    let sv = build_sect_detail_with_data(Some("s1"), &session, &db, Some(&gd)).expect("sect view");
    assert!(sv.player_expelled);
    let vas = sv
        .diplomacy
        .iter()
        .find(|d| d.sect_id == "s2")
        .expect("vassal row");
    assert!(vas.is_vassal);
    assert_eq!(vas.sect_key, "vassal_clan");
    assert!(!sv.treasury_shop.is_empty());
    assert!(sv.treasury_shop.iter().all(|i| i.item_id != "i5"));
}

/// `[CONTRACT-SYNC]`: `WorldSummaryView` (`C-08`), `ObserverDashboardView` (`C-09` + `"npc"->"person"`),
/// `PlaceDetailView.residents` (`C-11`), and `QuestSummaryDto.total_stages` (`C-11` + `RC5C-P2-07`).
#[test]
fn world_summary_observer_place_quest_c08_c09_c11_producers() {
    let gd = shared_game_data();
    let mut host = SimHost::default();
    host.db.regions.insert(
        RegionId::from_u32(1).expect("r1"),
        RegionRecord {
            id: "r1".to_owned(),
            name: "Jade Valley".to_owned(),
            ..RegionRecord::default()
        },
    );

    let (l1_id, mut l1) = mk_place(1, "Jade Town", "r1", [5, 5]);
    l1.temp_c = Some(22.0);
    l1.extras.insert("biome".to_owned(), json!("bamboo_grove"));
    l1.extras
        .insert("climate_band".to_owned(), json!("temperate"));
    host.db.upsert_place(l1_id, l1);

    let (p1_id, mut p1) = mk_person(1, "Protagonist");
    p1.is_player = true;
    p1.location_id = Some("l1".to_owned());
    host.db.upsert_person(p1_id, p1);
    host.session.player_id = "p1".to_owned();
    host.session.playthrough_status = "active".to_owned();
    host.session.playthrough_mode = "sandbox".to_owned();

    let (p2_id, mut p2) = mk_person(2, "Fallen Rival");
    p2.alive = false;
    p2.death_cause = Some("Tribulation".to_owned());
    host.db.upsert_person(p2_id, p2);

    let ws = host.world_summary();
    assert_eq!(ws.playthrough_status, "active");
    assert_eq!(ws.biome.as_deref(), Some("bamboo_grove"));
    assert_eq!(ws.region_name.as_deref(), Some("Jade Valley"));
    assert_eq!(ws.climate_band.as_deref(), Some("temperate"));
    assert_eq!(ws.temp_c, Some(22.0));

    let place = build_place_detail("l1", &host.db).expect("place detail");
    assert_eq!(place.residents.len(), 1);
    assert_eq!(place.residents[0].person_id, "p1");
    assert_eq!(place.residents[0].name, "Protagonist");

    let mut obs_state = OrdMap::new();
    obs_state.insert("milestones".to_owned(), json!(["first_decade"]));
    host.db.world.w_observer_state = Some(obs_state);
    let mut arcs_map = OrdMap::new();
    arcs_map.insert(
        "active".to_owned(),
        json!([{ "arc_id": "arc_1", "family": "revenge", "stage": 1, "state": "active", "roles": { "lead_a": "p1" } }]),
    );
    host.db.world.w_npc_arcs = Some(arcs_map);
    let mut watched = OrdMap::new();
    watched.insert("p2".to_owned(), "npc".to_owned());

    let obs = build_observer_dashboard(&ObserverDashboardParams {
        year: 1200,
        season: 0,
        observer_mode: true,
        sandbox_enabled: true,
        storyteller_preset: "standard",
        locale: "en",
        watched_targets: &watched,
        pinned_replays: &[],
        db: &host.db,
    });
    assert!(obs.sandbox_enabled);
    assert_eq!(obs.milestones, vec!["first_decade"]);
    assert_eq!(obs.arcs.len(), 1);
    assert_eq!(obs.memorials.len(), 1);
    assert_eq!(obs.watched[0].target_kind, "person");

    if let Some((_, tid, tpl)) = gd
        .quest_templates
        .iter()
        .find(|(_, _, t)| !t.stages.is_empty())
    {
        let mut q = QuestRecord::default();
        q.fields.insert("status".to_owned(), json!("active"));
        q.fields.insert("person_id".to_owned(), json!("p1"));
        q.fields.insert("template_id".to_owned(), json!(tid));
        host.db.quests.insert("q1".to_owned(), q);

        let mut offer = QuestRecord::default();
        offer.fields.insert("status".to_owned(), json!("offered"));
        offer.fields.insert("person_id".to_owned(), json!("p1"));
        offer.fields.insert("place_id".to_owned(), json!("l99"));
        host.db.quests.insert("q_off".to_owned(), offer);

        let qv = build_quests_state_for(&host.session, &host.db, Some(&gd));
        assert_eq!(
            qv.active_quests[0].total_stages,
            Some(u32::try_from(tpl.stages.len()).expect("len"))
        );
        let off = qv
            .board_offers
            .iter()
            .find(|o| o.offer_id == "q_off")
            .expect("offer");
        assert_eq!(off.board_id, "l99");
        assert!(!off.is_local);
    }

    let reply = host.dispatch_view(ViewReq::CharacterFinder {
        query: String::new(),
        realm_filter: None,
        sect_filter: None,
        alive_only: true,
        offset: 0,
        limit: 10,
        person_ids: None,
        location_filter: Some("l1".to_owned()),
        in_active_drama: None,
        trait_filter: None,
        sort_by: None,
        sort_dir: None,
        known_only: None,
    });
    assert!(matches!(reply, Reply::CharacterFinder(v) if v.total == 1));
}
