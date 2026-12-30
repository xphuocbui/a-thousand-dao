//! Wave 14 Sub-Lane `5C` P1 wire/view contract tests (`RC14-5C-15..18`, `IC-W14-M2-04`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{Command, WireRequest};
use sim_core::{EventId, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::records_entities::{PersonTechDefRecord, PersonTechRecord};
use sim_data::{
    EventRecord, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, QuestRecord,
    SectRecord,
};
use sim_session::SimHost;
use sim_session::views::character::{build_character_detail, build_inventory};
use sim_session::views::craft_abode::{
    build_abode_detail_with_data, build_refining_detail, build_talisman_detail,
};
use sim_session::views::dao::build_dao_do_state_cached;
use sim_session::views::observer_god::{ObserverDashboardParams, build_observer_dashboard};
use sim_session::views::story::build_quests_state_for;
use sim_session::views::world::build_sect_detail_with_data;
use sim_state::{SessionState, WorldDb};

fn shared_gd() -> &'static Arc<GameData> {
    static GD: OnceLock<Arc<GameData>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        match GameData::load(&FsAssetSource::new(dir, None)) {
            Ok(gd) => Arc::new(gd),
            Err(e) => unreachable!("load GameData: {e}"),
        }
    })
}

fn pid(n: u32) -> PersonId {
    PersonId::from_u32(n).unwrap_or_else(|| unreachable!("pid {n}"))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::from_u32(n).unwrap_or_else(|| unreachable!("lid {n}"))
}

fn iid(n: u32) -> ItemId {
    ItemId::from_u32(n).unwrap_or_else(|| unreachable!("iid {n}"))
}

fn sid(n: u32) -> SectId {
    SectId::from_u32(n).unwrap_or_else(|| unreachable!("sid {n}"))
}

fn mk_person(n: u32, name: &str) -> (PersonId, PersonRecord) {
    let id = pid(n);
    (
        id,
        PersonRecord {
            id: id.to_string(),
            name: name.to_owned(),
            alive: true,
            ..PersonRecord::default()
        },
    )
}

#[test]
fn rc14_5c_15_cong_phap_slots_aux_empty_cap6_gate_and_tech_kind() {
    let mut db = WorldDb::default();
    let (p1_id, mut p1) = mk_person(1, "Initiate");
    p1.is_player = true;
    p1.main_tech = Some("t_main".to_owned());
    p1.techniques.insert(
        "t_main".to_owned(),
        PersonTechRecord {
            layer: Some(2),
            def: Some(Arc::new(PersonTechDefRecord {
                name: "Azure Main".to_owned(),
                tech_kind: "main".to_owned(),
                ..PersonTechDefRecord::default()
            })),
            ..PersonTechRecord::default()
        },
    );
    p1.techniques.insert(
        "t_aux".to_owned(),
        PersonTechRecord {
            layer: Some(1),
            def: Some(Arc::new(PersonTechDefRecord {
                name: "Cloud Step".to_owned(),
                tech_kind: "aux".to_owned(),
                ..PersonTechDefRecord::default()
            })),
            ..PersonTechRecord::default()
        },
    );
    db.upsert_person(p1_id, p1);
    let session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };

    let view = build_character_detail(None, &session, &db, Some(shared_gd())).expect("char");
    let slot_names: Vec<&str> = view.cong_phap.iter().map(|s| s.slot.as_str()).collect();
    assert_eq!(slot_names, vec!["main", "aux:0", "aux:1"]);
    assert_eq!(view.cong_phap[0].tech_kind.as_deref(), Some("main"));
    assert_eq!(view.cong_phap[1].tech_id, None);
    assert_eq!(view.cong_phap[2].tech_id, None);
    let m_aux = view
        .known_manuals
        .iter()
        .find(|m| m.tech_id.as_deref() == Some("t_aux"))
        .expect("t_aux");
    assert_eq!(m_aux.tech_kind.as_deref(), Some("aux"));

    // Unlocking Cap #6 exposes the `"second"` slot.
    db.people.get_mut(p1_id).expect("p1").capabilities = Some(json!([6]));
    let view_c6 = build_character_detail(None, &session, &db, Some(shared_gd())).expect("char");
    let slots_c6: Vec<&str> = view_c6.cong_phap.iter().map(|s| s.slot.as_str()).collect();
    assert_eq!(slots_c6, vec!["main", "second", "aux:0", "aux:1"]);
}

#[test]
fn rc14_5c_16_abode_can_leave_abode_false_for_rented_residence() {
    let mut db = WorldDb::default();
    db.upsert_place(
        lid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Town Inn".to_owned(),
            kind: Some("town".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        lid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Cave".to_owned(),
            kind: Some("abode".to_owned()),
            ..PlaceRecord::default()
        },
    );
    let (p1_id, mut p1) = mk_person(1, "Tenant");
    p1.is_player = true;
    p1.home_id = Some("l1".to_owned());
    p1.extras.insert("residence_grade".to_owned(), json!(2));
    db.upsert_person(p1_id, p1);
    let session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };

    let rented = build_abode_detail_with_data(&session, &db, None);
    assert!(rented.is_rented);
    assert!(!rented.can_leave_abode);

    if let Some(p) = db.people.get_mut(p1_id) {
        p.home_id = Some("l2".to_owned());
        p.abode_grade = Some(2);
        p.extras.shift_remove("residence_grade");
    }
    let owned = build_abode_detail_with_data(&session, &db, None);
    assert!(!owned.is_rented);
    assert!(owned.can_leave_abode);
}

#[test]
fn rc14_5c_17_item_eligibility_and_paused_workshop_jobs() {
    let mut db = WorldDb::default();
    let (p1_id, mut p1) = mk_person(1, "Craftsman");
    p1.is_player = true;
    p1.extras.insert(
        "multi_job".to_owned(),
        json!({ "kind": "seal_phu_bao", "step": 1, "paused": true }),
    );
    p1.sealing_job = Some(json!({ "pattern_id": "phu_bao_t3", "step": 1, "paused": true }));
    db.upsert_person(p1_id, p1);

    let mut stolen_extras = OrdMap::new();
    stolen_extras.insert("sect_owner_id".to_owned(), json!("s1"));
    db.upsert_item(
        iid(1),
        ItemRecord {
            id: "i1".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("material".to_owned()),
            value: Some(50.0),
            extras: stolen_extras,
            ..ItemRecord::default()
        },
    );
    let mut contra_extras = OrdMap::new();
    contra_extras.insert("contraband_tag".to_owned(), json!("forbidden_ash"));
    db.upsert_item(
        iid(2),
        ItemRecord {
            id: "i2".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            value: Some(40.0),
            extras: contra_extras,
            ..ItemRecord::default()
        },
    );
    // Common Tier-1 Grade-2 artifact: fungible, NOT fenceable, NOT consignable.
    db.upsert_item(
        iid(3),
        ItemRecord {
            id: "i3".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            tier: Some(1),
            grade: Some(2),
            value: Some(100.0),
            ..ItemRecord::default()
        },
    );
    // Tier-3 Grade-3 artifact: non-fungible, fenceable, AND consignable.
    db.upsert_item(
        iid(4),
        ItemRecord {
            id: "i4".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            tier: Some(3),
            grade: Some(3),
            value: Some(1200.0),
            ..ItemRecord::default()
        },
    );

    let session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    let inv = build_inventory(None, None, 0, 50, &session, &db, None);
    let by_id = |id: &str| inv.items.iter().find(|c| c.id == id).expect("card");
    assert!(by_id("i1").fence_eligible);
    assert!(by_id("i2").fence_eligible);
    assert!(!by_id("i3").is_non_fungible);
    assert!(!by_id("i3").fence_eligible);
    assert!(!by_id("i3").consign_eligible);
    assert!(by_id("i4").is_non_fungible);
    assert!(by_id("i4").fence_eligible);
    assert!(by_id("i4").consign_eligible);

    let ref_v = build_refining_detail(&session, &db, None);
    assert!(ref_v.active_multi_job_paused);
    let tal_v = build_talisman_detail(&session, &db, None);
    assert!(tal_v.active_sealing_job_paused);
}

#[test]
fn rc14_5c_18_hydrated_cross_crate_dto_fields_and_pavilion_terms() {
    let mut host = SimHost::new(42);
    let set_req = serde_json::to_vec(&WireRequest::Command {
        command: Command::SetRetreatWakePrefs {
            wake_on_event: false,
            wake_on_season_cap: false,
            max_seasons: 77,
            wake_quest_deadline: None,
            wake_heart_demon: None,
            wake_watched_auction: None,
            wake_upkeep_shortfall: None,
            wake_open_secret_realm: None,
            wake_ripe_herb: None,
        },
        locale: Some("en".to_owned()),
    })
    .expect("req");
    let _ = host.post(&set_req);
    let ws = host.world_summary();
    assert!(!ws.retreat_wake_on_event);
    assert!(!ws.retreat_wake_on_season_cap);
    assert_eq!(ws.retreat_max_seasons, 77);

    // ObserverDashboardView.total_events_count & active_era_id
    let mut db = WorldDb::default();
    for i in 1..=20_u32 {
        db.events.insert(
            EventId::from_u32(i).expect("eid"),
            EventRecord {
                id: format!("e{i}"),
                news: Some(true),
                text: format!("Headline {i}"),
                ..EventRecord::default()
            },
        );
    }
    let mut ledgers = OrdMap::new();
    ledgers.insert("active_era_id".to_owned(), json!("golden_trade"));
    db.world.w_world_ledgers = Some(ledgers);
    let watched = OrdMap::new();
    let obs = build_observer_dashboard(&ObserverDashboardParams {
        year: 1205,
        season: 2,
        observer_mode: true,
        sandbox_enabled: false,
        storyteller_preset: "standard",
        locale: "en",
        watched_targets: &watched,
        pinned_replays: &[],
        db: &db,
    });
    assert_eq!(obs.total_events_count, 20);
    assert_eq!(obs.recent_headlines.len(), 12);
    assert_eq!(obs.active_era_id.as_deref(), Some("golden_trade"));

    // QuestSummaryDto.current_stage_kind
    let mut q_fields = OrdMap::new();
    q_fields.insert("status".to_owned(), json!("active"));
    q_fields.insert("stage".to_owned(), json!(1));
    q_fields.insert(
        "stages".to_owned(),
        json!([{ "kind": "visit" }, { "kind": "mission" }]),
    );
    db.quests.insert(
        "q1".to_owned(),
        QuestRecord {
            id: "q1".to_owned(),
            fields: q_fields,
        },
    );
    let session = SessionState::default();
    let qv = build_quests_state_for(&session, &db, None);
    assert_eq!(qv.active_quests.len(), 1);
    assert_eq!(
        qv.active_quests[0].current_stage_kind.as_deref(),
        Some("mission")
    );

    // DaoDoView.capabilities
    let (p1_id, mut p1) = mk_person(1, "Dao Sage");
    p1.is_player = true;
    p1.capabilities = Some(json!([21, 6, 21]));
    db.upsert_person(p1_id, p1);
    let sess_p1 = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    let dao = build_dao_do_state_cached(None, &sess_p1, &db, None, None, None, None).expect("dao");
    assert_eq!(dao.capabilities, vec![6, 21]);

    // IC-W14-M2-04: SectView.treasury_shop applies `sim_world::sects::pavilion_manual_terms`.
    let gd = shared_gd();
    if let Some((mid, expected)) = gd.items_cong_phap.templates.iter().find_map(|(_, k, _)| {
        sim_world::sects::pavilion_manual_terms(gd, "thien_xu", k).map(|t| (k.to_owned(), t))
    }) {
        db.sects.insert(
            sid(1),
            SectRecord {
                id: "s1".to_owned(),
                key: "thien_xu".to_owned(),
                name: "Thiên Xu".to_owned(),
                status: Some("active".to_owned()),
                ..SectRecord::default()
            },
        );
        db.upsert_item(
            iid(99),
            ItemRecord {
                id: "i99".to_owned(),
                owner_id: Some("sect:s1".to_owned()),
                kind: Some("cong_phap".to_owned()),
                template_id: Some(mid),
                ..ItemRecord::default()
            },
        );
        let sv = build_sect_detail_with_data(Some("s1"), &sess_p1, &db, Some(gd)).expect("sect");
        let row = sv
            .treasury_shop
            .iter()
            .find(|r| r.item_id == "i99")
            .expect("pavilion manual row");
        // RC16-5C-02: owned `sect:<sid>` treasury items charge LT (`v_appraised`, `cost_contrib == 0.0`)
        // matching `actions/sects_shop.rs:294-298`, while preserving pavilion `min_rank`.
        assert!(row.cost_contrib.abs() < 1e-6);
        assert!(row.cost_lt >= 1.0);
        assert_eq!(row.min_rank, expected.req_rank);
    }
}
