//! Wave 16 Sub-Lane `5C` FoW, Legends, PendingModal, Observer, News & Agency tests
//! (`RC16-5C-03`, `RC16-5C-08`, `RC16-5C-17`, `RC16-5C-22`, `RC16-5C-26`, `RC16-5C-27`).

use std::collections::BTreeSet;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{FrontendBlock, PendingModalPayload, TravelerFilter, TravelerScope};
use sim_core::{EventId, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{
    EventRecord, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, SectRecord,
};
use sim_session::host_views::{MapSnapshotParams, build_map_snapshot_with_watched};
use sim_session::views::lifecycle::build_pending_modal_for;
use sim_session::views::observer_god::{
    CharacterFinderQuery, ObserverDashboardParams, build_character_finder_for,
    build_observer_dashboard_with_gd, build_world_legends_for,
};
use sim_session::views::story::build_news_feed_for;
use sim_state::{SessionState, WorldDb, import_godot_json_save};

type TestRes = Result<(), String>;

const Y200: &[u8] = include_bytes!("../../../tests/sim-oracle-tests/fixtures/y200_prestate.json");

fn shared_gd() -> Result<Arc<GameData>, String> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| format!("load GameData: {e}"))
    })
    .clone()
}

fn load_y200() -> Result<(SessionState, WorldDb), String> {
    let save = import_godot_json_save(Y200).map_err(|e| format!("import y200: {e}"))?;
    Ok((save.session, save.db))
}

fn pid(n: u32) -> Result<PersonId, String> {
    PersonId::from_u32(n).ok_or_else(|| format!("bad pid {n}"))
}

fn lid(n: u32) -> Result<PlaceId, String> {
    PlaceId::from_u32(n).ok_or_else(|| format!("bad lid {n}"))
}

fn iid(n: u32) -> Result<ItemId, String> {
    ItemId::from_u32(n).ok_or_else(|| format!("bad iid {n}"))
}

#[test]
fn rc16_5c_03_world_legends_mortal_fow_and_relic_dedup() -> TestRes {
    let (mut session, mut db) = load_y200()?;
    session.knowledge.clear();

    let i1 = iid(990_001)?;
    let i2 = iid(990_002)?;
    let i3 = iid(990_003)?;
    let mut dup1 = ItemRecord {
        id: i1.to_string(),
        name: Some("Thiên Ma Cổ Kiếm".to_owned()),
        named: Some("thien_ma_co_kiem".to_owned()),
        template_id: Some("thien_ma_co_kiem".to_owned()),
        kind: Some("artifact".to_owned()),
        rarity: Some(4),
        unique: Some(true),
        owner_id: Some("p999999".to_owned()),
        ..ItemRecord::default()
    };
    dup1.extras
        .insert("location_id".to_owned(), json!("l999999"));
    let dup2 = ItemRecord {
        id: i2.to_string(),
        ..dup1.clone()
    };
    let lost_relic = ItemRecord {
        id: i3.to_string(),
        name: Some("Thất Lạc Cổ Đỉnh".to_owned()),
        named: Some("that_lac_co_dinh".to_owned()),
        rarity: Some(4),
        unique: Some(true),
        lost: Some(true),
        ..ItemRecord::default()
    };
    let spid = lid(999_999)?;
    let hpid = pid(999_999)?;
    db.places.insert(
        spid,
        PlaceRecord {
            id: spid.to_string(),
            name: "Bí Cảnh Vô Ảnh".to_owned(),
            kind: Some("secret".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.upsert_person(
        hpid,
        PersonRecord {
            id: hpid.to_string(),
            name: "Ẩn Thế Lão Tổ".to_owned(),
            alive: true,
            location_id: Some(spid.to_string()),
            ..PersonRecord::default()
        },
    );
    db.upsert_item(i1, dup1);
    db.upsert_item(i2, dup2);
    db.upsert_item(i3, lost_relic);

    // Put synthetic chronicled relic with unseen holder into w_world_ledgers["artifacts"]
    // AND two duplicate db.items copies + a lost relic to test dedup, lost-exclusion, and FoW.
    let mut ledgers = db.world.w_world_ledgers.clone().unwrap_or_default();
    let mut art_obj = ledgers
        .get("artifacts")
        .and_then(serde_json::Value::as_object)
        .cloned()
        .unwrap_or_default();
    art_obj.insert(
        "thien_ma_co_kiem".to_owned(),
        json!({
            "id": "thien_ma_co_kiem",
            "item_id": i1.to_string(),
            "named": "thien_ma_co_kiem",
            "name": "Thiên Ma Cổ Kiếm",
            "holder_id": hpid.to_string(),
            "holder_name": "Ẩn Thế Lão Tổ",
            "grade": 5
        }),
    );
    ledgers.insert("artifacts".to_owned(), serde_json::Value::Object(art_obj));
    db.world.w_world_ledgers = Some(ledgers);

    let mortal = build_world_legends_for(200, "en", &db, Some(&session), false);
    let observer = build_world_legends_for(200, "en", &db, Some(&session), true);

    let mut seen_names = BTreeSet::new();
    for r in &mortal.relics {
        if !seen_names.insert(r.name.clone()) {
            return Err(format!("duplicate relic in mortal legends: {}", r.name));
        }
        if r.relic_id == i3.to_string() {
            return Err("lost relic must be excluded from WorldLegendsView".to_owned());
        }
        if r.holder_name.as_deref() == Some("Ẩn Thế Lão Tổ") {
            return Err("unencountered relic holder leaked in mortal legends".to_owned());
        }
        if r.holder_name.as_deref() == Some("Bí Cảnh Vô Ảnh") {
            return Err("secret place leaked on relic in mortal legends".to_owned());
        }
    }

    let m_rel = mortal
        .relics
        .iter()
        .find(|r| r.name == "Thiên Ma Cổ Kiếm")
        .ok_or("missing synthetic unique relic in mortal legends")?;
    if m_rel.holder_id.is_some()
        || m_rel
            .holder_name
            .as_deref()
            .is_some_and(|n| n.contains("Ẩn Thế"))
    {
        return Err(format!(
            "expected masked holder in mortal mode, got id={:?} name={:?}",
            m_rel.holder_id, m_rel.holder_name
        ));
    }
    let o_rel = observer
        .relics
        .iter()
        .find(|r| r.name == "Thiên Ma Cổ Kiếm")
        .ok_or("missing synthetic unique relic in observer legends")?;
    if o_rel.holder_name.as_deref() != Some("Ẩn Thế Lão Tổ") {
        return Err(format!(
            "observer should see unmasked holder, got {:?}",
            o_rel.holder_name
        ));
    }

    if mortal.relics.is_empty() {
        return Err("expected relics in y200 WorldLegendsView".to_owned());
    }
    Ok(())
}

#[test]
fn rc16_5c_03_pending_modal_priority_and_observer_life_over() -> TestRes {
    let mut db = WorldDb::default();
    let p1 = pid(1)?;
    db.upsert_person(
        p1,
        PersonRecord {
            id: p1.to_string(),
            name: "Player".to_owned(),
            alive: true,
            realm_index: 1,
            ..PersonRecord::default()
        },
    );

    let mut session = SessionState {
        player_id: p1.to_string(),
        pending_perk_offer: vec![json!({"id": "p_a", "name": "Perk A"})],
        pending_way_glimpse: json!({"ways": [{"way_id": "kiem"}]}),
        pending_tribulation_reward: json!({"realm_index": 1, "choices": ["r1"]}),
        pending_event: json!({"id": "ev_1", "title": "Test", "choices": []}),
        pending_mercy: json!({"reason": "hp"}),
        ..SessionState::default()
    };

    let m1 = build_pending_modal_for(&session, &db, None, "en", false);
    if !matches!(m1.payload, PendingModalPayload::PerkPicker { .. }) {
        return Err(format!("expected PerkPicker first, got {m1:?}"));
    }

    session.pending_perk_offer.clear();
    let m2 = build_pending_modal_for(&session, &db, None, "en", false);
    if !matches!(m2.payload, PendingModalPayload::WayGlimpse { .. }) {
        return Err(format!("expected WayGlimpse second, got {m2:?}"));
    }

    session.pending_way_glimpse = serde_json::Value::Null;
    let m3 = build_pending_modal_for(&session, &db, None, "en", false);
    if !matches!(m3.payload, PendingModalPayload::TribulationReward { .. }) {
        return Err(format!("expected TribulationReward third, got {m3:?}"));
    }

    session.pending_tribulation_reward = serde_json::Value::Null;
    let m4 = build_pending_modal_for(&session, &db, None, "en", false);
    if !matches!(m4.payload, PendingModalPayload::Event { .. }) {
        return Err(format!("expected Event fourth, got {m4:?}"));
    }

    session.pending_event = serde_json::Value::Null;
    let m5 = build_pending_modal_for(&session, &db, None, "en", false);
    if !matches!(m5.payload, PendingModalPayload::Mercy { .. }) {
        return Err(format!("expected Mercy fifth, got {m5:?}"));
    }

    session.pending_mercy = serde_json::Value::Null;
    session.life_over = true;
    if let Some(p) = db.people.get_mut(p1) {
        p.alive = false;
    }
    let m_dead_mortal = build_pending_modal_for(&session, &db, None, "en", false);
    if !matches!(m_dead_mortal.payload, PendingModalPayload::LifeOver { .. }) {
        return Err(format!(
            "dead mortal must get LifeOver, got {m_dead_mortal:?}"
        ));
    }
    let m_dead_obs = build_pending_modal_for(&session, &db, None, "en", true);
    if matches!(m_dead_obs.payload, PendingModalPayload::LifeOver { .. }) {
        return Err("observer_mode=true must suppress LifeOver".to_owned());
    }

    session.player_id.clear();
    session.playthrough_status = "observer".to_owned();
    let m_detached = build_pending_modal_for(&session, &db, None, "en", false);
    if matches!(m_detached.payload, PendingModalPayload::LifeOver { .. }) {
        return Err("detached observer session must suppress LifeOver".to_owned());
    }
    Ok(())
}

#[test]
fn rc16_5c_08_and_27_mortal_fow_finder_dashboard_outliner_and_self() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let l1 = lid(1)?;
    let l2 = lid(2)?;
    db.places.insert(
        l1,
        PlaceRecord {
            id: l1.to_string(),
            name: "Thanh Vân Trấn".to_owned(),
            kind: Some("town".to_owned()),
            tile: Some(json!([10, 12])),
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l2,
        PlaceRecord {
            id: l2.to_string(),
            name: "Huyền Minh Bí Cảnh".to_owned(),
            kind: Some("secret".to_owned()),
            tile: Some(json!([42, 44])),
            ..PlaceRecord::default()
        },
    );

    let p1 = pid(1)?;
    let p2 = pid(2)?;
    let player = PersonRecord {
        id: p1.to_string(),
        name: "Lâm Phàm".to_owned(),
        is_player: true,
        alive: true,
        level: 12,
        gender: Some("male".to_owned()),
        location_id: Some(l1.to_string()),
        ..PersonRecord::default()
    };
    let hidden_npc = PersonRecord {
        id: p2.to_string(),
        name: "Huyết Sát Ma Tôn".to_owned(),
        alive: true,
        level: 88,
        gender: Some("female".to_owned()),
        location_id: Some(l2.to_string()),
        observer_watched: Some(true),
        agent: Some(json!({"travel": {"from": "l2", "to": "l1", "progress": 0.5}})),
        ..PersonRecord::default()
    };
    db.upsert_person(p1, player);
    db.upsert_person(p2, hidden_npc);

    let mut session = SessionState {
        player_id: p1.to_string(),
        ..SessionState::default()
    };
    session
        .knowledge
        .insert("places".to_owned(), json!([l1.to_string()]));

    let q_all = CharacterFinderQuery {
        query: "",
        realm_filter: None,
        sect_filter: None,
        alive_only: false,
        offset: 0,
        limit: 50,
        person_ids: None,
        location_filter: None,
        in_active_drama: None,
        trait_filter: None,
        ..CharacterFinderQuery::default()
    };
    let finder_mortal_all =
        build_character_finder_for(&q_all, &db, Some(&session), false, Some(&gd));
    let row_p2 = finder_mortal_all
        .rows
        .iter()
        .find(|r| r.person_id == p2.to_string())
        .ok_or("p2 missing from finder")?;
    if row_p2.location_id.is_some() {
        return Err(format!(
            "mortal finder must mask unencountered NPC location_id, got {:?}",
            row_p2.location_id
        ));
    }
    if row_p2.sex.as_deref() != Some("female") {
        return Err(format!(
            "expected sex=female on finder row, got {:?}",
            row_p2.sex
        ));
    }

    let q_loc = CharacterFinderQuery {
        location_filter: Some("l2"),
        ..q_all
    };
    let finder_mortal_filtered =
        build_character_finder_for(&q_loc, &db, Some(&session), false, Some(&gd));
    if !finder_mortal_filtered.rows.is_empty() {
        return Err("mortal finder location_filter must not match unencountered NPC".to_owned());
    }
    let finder_obs_filtered =
        build_character_finder_for(&q_loc, &db, Some(&session), true, Some(&gd));
    if finder_obs_filtered.rows.len() != 1 {
        return Err("observer finder location_filter should see p2 at l2".to_owned());
    }

    let mut watched = OrdMap::new();
    watched.insert(p2.to_string(), "person".to_owned());
    watched.insert(l2.to_string(), "place".to_owned());
    let dash_mortal = build_observer_dashboard_with_gd(
        &ObserverDashboardParams {
            year: 100,
            season: 0,
            observer_mode: false,
            sandbox_enabled: false,
            storyteller_preset: "balanced",
            locale: "en",
            watched_targets: &watched,
            pinned_replays: &[],
            db: &db,
        },
        Some(&session),
        Some(&gd),
    );
    for w in &dash_mortal.watched {
        if w.target_id == p2.to_string() && w.label.contains("Huyết Sát") {
            return Err("mortal dashboard leaked unseen watched NPC name".to_owned());
        }
        if w.target_id == l2.to_string() && w.label.contains("Bí Cảnh") {
            return Err("mortal dashboard leaked unseen watched secret place name".to_owned());
        }
    }
    let dash_obs = build_observer_dashboard_with_gd(
        &ObserverDashboardParams {
            year: 100,
            season: 0,
            observer_mode: true,
            sandbox_enabled: false,
            storyteller_preset: "balanced",
            locale: "en",
            watched_targets: &watched,
            pinned_replays: &[],
            db: &db,
        },
        Some(&session),
        Some(&gd),
    );
    let obs_p2 = dash_obs
        .watched
        .iter()
        .find(|w| w.target_id == p2.to_string())
        .ok_or("p2 missing in observer dashboard")?;
    if obs_p2.alive != Some(true) || obs_p2.place_id.as_deref() != Some("l2") {
        return Err(format!(
            "observer watched entry missing alive/place_id: {obs_p2:?}"
        ));
    }

    let frontend = FrontendBlock {
        outliner_pins: vec![p1.to_string(), p2.to_string()],
        map_traveler_filter: TravelerFilter {
            mortal: TravelerScope::Watched,
            observer: TravelerScope::Watched,
        },
        ..FrontendBlock::default()
    };
    let snap_mortal = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 100,
        season: 0,
        lens: "political",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &OrdMap::new(),
        session: &session,
        db: &db,
        game_data: Some(&gd),
    });
    let self_pin = snap_mortal
        .outliner_items
        .iter()
        .find(|o| o.pin_id == p1.to_string())
        .ok_or("self pin missing")?;
    if self_pin.title != "Lâm Phàm" || self_pin.tile != Some([10, 12]) {
        return Err(format!(
            "RC16-5C-27 player self pin must be visible, got {self_pin:?}"
        ));
    }
    let unseen_pin = snap_mortal
        .outliner_items
        .iter()
        .find(|o| o.pin_id == p2.to_string())
        .ok_or("p2 pin missing")?;
    if unseen_pin.title != "???" || unseen_pin.subtitle.is_some() || unseen_pin.tile.is_some() {
        return Err(format!(
            "RC16-5C-08 unseen mortal outliner pin leaked data: {unseen_pin:?}"
        ));
    }

    let frontend_obs = FrontendBlock {
        outliner_pins: vec![p1.to_string()],
        map_traveler_filter: TravelerFilter {
            mortal: TravelerScope::Watched,
            observer: TravelerScope::Watched,
        },
        ..FrontendBlock::default()
    };
    let snap_obs = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 100,
        season: 0,
        lens: "political",
        locale: "en",
        observer_mode: true,
        frontend: &frontend_obs,
        watched_targets: &OrdMap::new(),
        session: &session,
        db: &db,
        game_data: Some(&gd),
    });
    let obs_has_p2 = snap_obs
        .travelers
        .iter()
        .any(|c| c.sample_person_id.as_deref() == Some(p2.to_string().as_str()));
    if !obs_has_p2 {
        return Err(
            "observer TravelerScope::Watched should include observer_watched NPC p2".to_owned(),
        );
    }
    Ok(())
}

#[test]
fn rc16_5c_17_truced_wars_not_active_in_legends() -> TestRes {
    let mut db = WorldDb::default();
    let s1 = SectId::from_u32(1).ok_or("s1")?;
    let s2 = SectId::from_u32(2).ok_or("s2")?;
    let mut wars_map = OrdMap::new();
    wars_map.insert(
        "active".to_owned(),
        json!([{
            "id": "war_1",
            "a": s1.to_string(),
            "d": s2.to_string(),
            "status": "active",
            "start_year": 95
        }]),
    );
    db.world.w_wars = Some(wars_map);
    db.sects.insert(
        s1,
        SectRecord {
            id: s1.to_string(),
            name: "Tông Một".to_owned(),
            truce: Some(json!({ s2.to_string(): 500 })),
            ..SectRecord::default()
        },
    );
    db.sects.insert(
        s2,
        SectRecord {
            id: s2.to_string(),
            name: "Tông Hai".to_owned(),
            ..SectRecord::default()
        },
    );
    let session = SessionState {
        year: 100,
        season: 0,
        ..SessionState::default()
    };
    let leg = build_world_legends_for(100, "en", &db, Some(&session), true);
    if leg.wars.iter().any(|w| w.status == "active") {
        return Err(format!(
            "truced war with until=500 at abs_season=400 must not be 'active': {:?}",
            leg.wars
        ));
    }
    Ok(())
}

#[test]
fn rc16_5c_22_and_26_news_secret_filter_and_tabs() -> TestRes {
    let (session, mut db) = load_y200()?;
    let pid_str = session.player_id.clone();

    let e_sec = EventId::from_u32(990_001).ok_or("e_sec")?;
    let ev_secret = EventRecord {
        id: e_sec.to_string(),
        year: 200,
        season: 0,
        kind: Some("conspiracy".to_owned()),
        people: vec![json!(pid_str.clone())],
        text: "Secret conspiracy leaked!".to_owned(),
        data: Some(json!({"secret": true})),
        ..EventRecord::default()
    };
    db.events.insert(e_sec, ev_secret);

    let e_pers = EventId::from_u32(990_002).ok_or("e_pers")?;
    let ev_personal = EventRecord {
        id: e_pers.to_string(),
        year: 200,
        season: 1,
        kind: Some("breakthrough".to_owned()),
        people: vec![json!(pid_str.clone())],
        text: "Secluded breakthrough".to_owned(),
        ..EventRecord::default()
    };
    db.events.insert(e_pers, ev_personal);

    let e_chron = EventId::from_u32(990_003).ok_or("e_chron")?;
    let ev_chron = EventRecord {
        id: e_chron.to_string(),
        year: 200,
        season: 2,
        kind: Some("era_shift".to_owned()),
        text: "Great Calamity Begins".to_owned(),
        data: Some(json!({"chronicle": true})),
        ..EventRecord::default()
    };
    db.events.insert(e_chron, ev_chron);

    let all_view = build_news_feed_for(None, 0, 500, "en", Some(&pid_str), &db);
    if all_view
        .rows
        .iter()
        .any(|r| r.text_markup.contains("Secret conspiracy"))
    {
        return Err("secret chronicle entry leaked into NewsView".to_owned());
    }

    let personal_view = build_news_feed_for(Some("personal"), 0, 100, "en", Some(&pid_str), &db);
    if !personal_view
        .rows
        .iter()
        .any(|r| r.text_markup.contains("Secluded breakthrough"))
    {
        return Err("personal tab missing player-involved news".to_owned());
    }
    if personal_view
        .rows
        .iter()
        .any(|r| r.text_markup.contains("Secret conspiracy"))
    {
        return Err("secret entry leaked into personal tab".to_owned());
    }

    let chron_view = build_news_feed_for(Some("chronicles"), 0, 100, "en", Some(&pid_str), &db);
    if !chron_view
        .rows
        .iter()
        .any(|r| r.text_markup.contains("Great Calamity Begins"))
    {
        return Err("chronicles tab missing era/chronicle news".to_owned());
    }
    Ok(())
}
