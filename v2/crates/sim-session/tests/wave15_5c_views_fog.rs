//! Wave 15 Sub-Lane `5C` view and fog-of-war regression tests
//! (`RC15-5C-02..06`, `08..10`, `15`, `16`, `21..26`, `28..30`, `32`, `34`, `37`, `IC-W15-M4-06`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{
    CodexStateView, FrontendBlock, MapPlacePin, MapSnapshotView, ObserverDashboardView,
    SettingsView, TravelerFilter, TravelerScope,
};
use sim_core::{EventId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, TieId};
use sim_data::{
    EventRecord, FsAssetSource, GameData, GreatProjectRecord, ItemRecord, PersonRecord,
    PlaceRecord, ProvinceRecord, RegionRecord, TieRecord,
};
use sim_session::SimHost;
use sim_session::host_views::{MapSnapshotParams, build_map_snapshot_with_watched};
use sim_session::views::character::build_character_detail;
use sim_session::views::lifecycle::build_codex_state_with_locale;
use sim_session::views::observer_god::{
    ObserverDashboardParams, build_observer_dashboard_for, build_world_legends,
};
use sim_session::views::story::build_relationships;
use sim_session::views::story::build_wiki_index;
use sim_session::views::tooltips::build_tooltip_detail_for;
use sim_session::views::world::{build_province_detail_for, build_sect_detail_with_data};
use sim_session::worldgen::{WorldGenOptions, generate_world};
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

fn pid(n: u32) -> PersonId {
    PersonId::from_u32(n).unwrap_or_else(|| unreachable!("pid {n}"))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::from_u32(n).unwrap_or_else(|| unreachable!("lid {n}"))
}

/// Session, world, game data, and whether the viewer is an observer.
type Src<'a> = (&'a SessionState, &'a WorldDb, Option<&'a GameData>, bool);

fn snap(
    (session, db, game_data, observer_mode): Src<'_>,
    lens: &str,
    locale: &str,
    pins: &[&str],
) -> MapSnapshotView {
    let frontend = FrontendBlock {
        outliner_pins: pins.iter().map(|p| (*p).to_owned()).collect(),
        map_traveler_filter: TravelerFilter {
            mortal: TravelerScope::Watched,
            observer: TravelerScope::All,
        },
        ..FrontendBlock::default()
    };
    build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1202,
        season: 0,
        lens,
        locale,
        observer_mode,
        frontend: &frontend,
        watched_targets: &OrdMap::new(),
        session,
        db,
        game_data,
    })
}

fn dashboard(
    db: &WorldDb,
    observer_mode: bool,
    session: Option<&SessionState>,
) -> ObserverDashboardView {
    let params = ObserverDashboardParams {
        year: 1202,
        season: 0,
        observer_mode,
        sandbox_enabled: false,
        storyteller_preset: "standard",
        locale: "en",
        watched_targets: &OrdMap::new(),
        pinned_replays: &[],
        db,
    };
    build_observer_dashboard_for(&params, session)
}

fn pin_ids(v: &MapSnapshotView) -> Vec<u32> {
    v.places.iter().map(|p| p.id).collect()
}

fn mk_place(n: u32, name: &str, kind: &str, tile: [i64; 2]) -> PlaceRecord {
    PlaceRecord {
        id: format!("l{n}"),
        name: name.to_owned(),
        kind: Some(kind.to_owned()),
        region_id: Some("r2".to_owned()),
        province_id: Some("v1".to_owned()),
        tile: Some(json!(tile)),
        ..PlaceRecord::default()
    }
}

/// Home `l1` (region 1), known town `l2`, undiscovered ruin `l3`, and hidden realm `l4`.
fn mk_world() -> (SessionState, WorldDb) {
    let mut db = WorldDb::default();
    for r in 1..=2 {
        db.regions.insert(
            RegionId::from_u32(r).unwrap_or_else(|| unreachable!()),
            RegionRecord {
                id: format!("r{r}"),
                name: format!("Region {r}"),
                ..RegionRecord::default()
            },
        );
    }
    db.provinces.insert(
        ProvinceId::from_u32(1).unwrap_or_else(|| unreachable!()),
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Prov".to_owned(),
            region_id: "r2".to_owned(),
            seat_place: Some("l3".to_owned()),
            places: ["l1", "l2", "l3", "l4"].map(str::to_owned).to_vec(),
            population: Some(100.0),
            capacity: Some(500.0),
            infra: Some(900.0),
            production_total: Some(40.0),
            ..ProvinceRecord::default()
        },
    );
    let mut home = mk_place(1, "Home", "village", [10, 10]);
    home.region_id = Some("r1".to_owned());
    db.upsert_place(lid(1), home);
    db.upsert_place(lid(2), mk_place(2, "Known Town", "town", [20, 20]));
    db.upsert_place(lid(3), mk_place(3, "Unseen Ruin", "ruin", [30, 30]));
    let mut secret = mk_place(4, "Secret Realm", "secret_realm", [40, 40]);
    secret.hidden = Some(true);
    db.upsert_place(lid(4), secret);
    db.upsert_person(
        pid(1),
        PersonRecord {
            id: "p1".to_owned(),
            name: "Player".to_owned(),
            alive: true,
            is_player: true,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    let mut session = SessionState {
        player_id: "p1".to_owned(),
        year: 1202,
        ..SessionState::default()
    };
    session
        .knowledge
        .insert("places".to_owned(), json!(["l1", "l2"]));
    (session, db)
}

fn add_traveler(db: &mut WorldDb, n: u32, travel: Value) {
    db.upsert_person(
        pid(n),
        PersonRecord {
            id: format!("p{n}"),
            name: format!("Traveler {n}"),
            alive: true,
            attitude: Some(json!(80)),
            location_id: Some("l2".to_owned()),
            agent: Some(json!({ "travel": travel })),
            ..PersonRecord::default()
        },
    );
}

/// `RC15-5C-02`: on a fresh Mortal world, one discovery adds exactly one pin.
#[test]
fn rc15_5c_02_first_discovery_expands_the_fresh_mortal_map() -> TestRes {
    let gd = shared_gd()?;
    let (mut session, db) =
        generate_world(&gd, 42, &WorldGenOptions::default()).map_err(|e| e.to_string())?;
    let see = |session: &SessionState, observer: bool| {
        pin_ids(&snap(
            (session, &db, Some(&gd), observer),
            "sect_realms",
            "en",
            &[],
        ))
    };
    let before = see(&session, false);
    let all = see(&session, true);
    assert!(before.len() > 100, "public map has {} pins", before.len());
    assert!(before.len() < all.len(), "wild places start undiscovered");
    let found = *all
        .iter()
        .find(|id| !before.contains(id))
        .ok_or("no undiscovered place")?;

    let slug = format!("l{found}");
    match session.knowledge.get_mut("places") {
        Some(Value::Array(a)) => a.push(json!(slug)),
        Some(Value::Object(m)) => {
            m.insert(slug, json!(true));
        }
        _ => {
            session.knowledge.insert("places".into(), json!([slug]));
        }
    }
    let after = see(&session, false);
    assert_eq!(after.len(), before.len() + 1);
    assert!(after.contains(&found) && before.iter().all(|id| after.contains(id)));

    // A save whose place knowledge starts empty must not collapse to that single find either.
    session
        .knowledge
        .insert("places".into(), json!([format!("l{found}")]));
    let sparse = see(&session, false);
    assert!(sparse.contains(&found) && sparse.len() > 100);
    Ok(())
}

/// `RC15-5C-03`: only real eras are listed; secret rows and boundary arrays never leak.
#[test]
fn rc15_5c_03_world_legends_eras_and_monotonic_event_count() -> TestRes {
    let (_, mut db) = load_y200()?;
    let legends = build_world_legends(1202, "en", &db);
    assert_eq!(legends.eras.len(), 1);
    let era = &legends.eras[0];
    assert_eq!(
        (era.era_id.as_str(), era.start_year, era.end_year),
        ("great_compact", 1200, None)
    );

    let dash = |db: &WorldDb| dashboard(db, true, None);
    let first = dash(&db);
    assert_eq!(first.active_era_id.as_deref(), Some("great_compact"));
    let raw = db.alloc_id("events");
    let eid = EventId::from_u32(raw).ok_or("event id")?;
    db.upsert_event(
        eid,
        EventRecord {
            id: eid.to_string(),
            year: 1202,
            text: "t".into(),
            ..EventRecord::default()
        },
    );
    let grown = dash(&db).total_events_count;
    assert!(grown > first.total_events_count);
    db.events.remove(eid);
    assert_eq!(dash(&db).total_events_count, grown, "pruning shrank it");

    // Without `dynamic_eras`, secret, hidden, and array rows are still filtered.
    if let Some(l) = db.world.w_world_ledgers.as_mut() {
        l.shift_remove("dynamic_eras");
        l.insert(
            "eras".to_owned(),
            json!([
                [1, 2],
                {"archetype_id": "hush", "secret": true, "start_year": 5},
                {"archetype_id": "veil", "kind": "hidden", "start_year": 6},
                {"year": 7, "end_year": 0, "text": "chronicle row"},
                {"archetype_id": "old_age", "start_year": 10, "end_year": 90},
                {"archetype_id": "great_compact", "start_year": 1200, "end_year": -1}
            ]),
        );
    }
    let eras = build_world_legends(1202, "en", &db).eras;
    let rows = eras.iter().map(|e| (e.era_id.as_str(), e.end_year));
    assert!(rows.eq([("old_age", Some(90)), ("great_compact", None)]));
    Ok(())
}

/// `RC15-5C-04`: all 37 dict relics parse, with the holder read from the last event.
#[test]
fn rc15_5c_04_dict_relics_keep_their_holder() -> TestRes {
    let (_, db) = load_y200()?;
    let relics = build_world_legends(1202, "en", &db).relics;
    let ledger = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("artifacts"));
    let ids = ledger.and_then(Value::as_object).ok_or("artifact dict")?;
    assert_eq!(ids.len(), 37);
    for id in ids.keys() {
        assert!(relics.iter().any(|r| r.relic_id == *id), "{id} dropped");
    }
    let seal = relics
        .iter()
        .find(|r| r.relic_id == "bac_than_an")
        .ok_or("bac_than_an missing")?;
    assert_eq!(seal.name, "Bắc Thần Ấn");
    assert_eq!(seal.holder_name.as_deref(), Some("Doãn Ngọc Hành"));
    Ok(())
}

/// `RC15-5C-05`: an outliner pin never unlocks a hidden place or an NPC the player cannot see.
#[test]
fn rc15_5c_05_outliner_pins_do_not_lift_fog() -> TestRes {
    let gd = shared_gd()?;
    let (session, mut db) = load_y200()?;
    let npc = db
        .by_place(lid(51))
        .iter()
        .copied()
        .find(|id| {
            db.people
                .get(*id)
                .is_some_and(|p| p.alive && !p.is_player && !p.is_beast)
        })
        .ok_or("no NPC at l51")?;
    let key = npc.to_string();
    let set_attitude = |db: &mut WorldDb, v: i64| {
        if let Some(p) = db.people.get_mut(npc) {
            p.attitude = Some(json!(v));
        }
    };
    let secret_name = db.places.get(lid(1509)).ok_or("l1509")?.name.clone();
    set_attitude(&mut db, 0);
    let view = |db: &WorldDb, observer: bool| {
        snap(
            (&session, db, Some(&gd), observer),
            "sect_realms",
            "en",
            &["l1509", "l51", &key],
        )
        .outliner_items
    };
    for observer in [false, true] {
        let items = view(&db, observer);
        assert_eq!(items.len(), 3);
        assert!(items[0].tile.is_none());
        assert!(!format!("{:?}", items[0]).contains(&secret_name));
        assert!(items[1].tile.is_some(), "known place l51 resolves");
        assert_eq!(items[2].tile.is_some(), observer);
    }
    set_attitude(&mut db, 80);
    assert!(view(&db, false)[2].tile.is_some(), "a friend is visible");
    Ok(())
}

/// `RC15-5C-06` + `RC15-5C-28`: agency-visible travelers show without leaking fogged endpoints.
#[test]
fn rc15_5c_06_and_28_travelers_never_leak_fogged_routes() {
    let (session, mut db) = mk_world();
    add_traveler(&mut db, 2, json!({"origin_id": "l2", "dest_id": "l4"}));
    let mortal = |db: &WorldDb, session: &SessionState, observer: bool| {
        snap((session, db, None, observer), "sect_realms", "en", &[]).travelers
    };
    for observer in [false, true] {
        let t = mortal(&db, &session, observer);
        assert_eq!(t.len(), 1, "visible without being pinned");
        assert_eq!((t[0].tile, t[0].place_id), ([20, 20], Some(2)));
        assert_eq!(t[0].route_tiles, vec![[20, 20]]);
    }
    // Undiscovered destination and raw waypoints: masked for a mortal, shown to an observer.
    add_traveler(
        &mut db,
        2,
        json!({"origin_id": "l2", "dest_id": "l3", "route": [[20, 20], [30, 30], [40, 40]]}),
    );
    assert_eq!(mortal(&db, &session, false)[0].route_tiles, vec![[20, 20]]);
    assert_eq!(
        mortal(&db, &session, true)[0].route_tiles,
        vec![[20, 20], [30, 30]]
    );
    // Standing inside a fogged place hides the traveler altogether.
    if let Some(p) = db.people.get_mut(pid(2)) {
        p.location_id = Some("l3".to_owned());
    }
    assert!(mortal(&db, &session, false).is_empty());
    // A traveler the mortal has no tie or rumour about stays off the map.
    if let Some(p) = db.people.get_mut(pid(2)) {
        p.location_id = Some("l2".to_owned());
        p.attitude = Some(json!(0));
    }
    assert!(mortal(&db, &session, false).is_empty());
}

/// `RC15-5C-08`: v1's unset `completed_year: 0` is not a finished Great Project.
#[test]
fn rc15_5c_08_zero_completed_year_is_unfinished() -> TestRes {
    let gd = shared_gd()?;
    let (session, db) = load_y200()?;
    let view = snap(
        (&session, &db, Some(&gd), true),
        "great_projects",
        "en",
        &[],
    );
    let done = |id: u32| -> Option<bool> {
        let pin: Option<&MapPlacePin> = view.places.iter().find(|p| p.id == id);
        pin.and_then(|p| p.project_completed)
    };
    for id in [12, 33, 34, 39, 47, 214, 874] {
        assert_eq!(done(id), Some(false), "l{id}");
    }
    for id in [5, 21, 181, 449, 1110] {
        assert_eq!(done(id), Some(true), "l{id}");
    }
    Ok(())
}

/// `RC15-5C-09`: the sect's aggregate works debt is reported once, not per building.
#[test]
fn rc15_5c_09_sect_works_due_is_not_multiplied() -> TestRes {
    let gd = shared_gd()?;
    let (session, db) = load_y200()?;
    let due = db
        .sects
        .iter()
        .find(|(_, s)| s.id == "s1")
        .and_then(|(_, s)| serde_json::to_value(s).ok())
        .and_then(|v| v.get("works_due").and_then(Value::as_f64))
        .ok_or("s1.works_due")?;
    assert!(due > 7_000.0);
    let view =
        build_sect_detail_with_data(Some("s1"), &session, &db, Some(&gd)).ok_or("s1 view")?;
    let sum: f64 = view.works.iter().map(|w| w.due_lt).sum();
    assert!(sum > 0.0 && sum <= due + 1e-3, "sum {sum} vs due {due}");
    Ok(())
}

/// `RC15-5C-10` + `RC15-5C-15`: province detail hides fogged seats and projects, and its headline
/// breakdowns no longer add unlike quantities.
#[test]
fn rc15_5c_10_and_15_province_detail_fog_and_breakdowns() -> TestRes {
    let (mut session, mut db) = mk_world();
    for place in ["l2", "l4"] {
        db.great_projects.insert(
            place.to_owned(),
            GreatProjectRecord {
                id: place.to_owned(),
                place_id: place.to_owned(),
                province_id: "v1".to_owned(),
                kind: "sky_tower".to_owned(),
                ..GreatProjectRecord::default()
            },
        );
    }
    let detail = |s: &SessionState, obs: bool| {
        build_province_detail_for("v1", Some(s), obs, &db).ok_or("v1 detail")
    };
    let v = detail(&session, false)?;
    let gps: Vec<&str> = v
        .great_projects
        .iter()
        .map(|g| g.place_id.as_str())
        .collect();
    assert_eq!(gps, vec!["l2"]);
    assert_eq!((v.seat_place_id, v.seat_tile), (None, None));
    assert_eq!(v.places.len(), 2);

    session
        .knowledge
        .insert("places".into(), json!(["l1", "l2", "l3"]));
    let found = detail(&session, false)?;
    assert_eq!(found.seat_place_id.as_deref(), Some("l3"));
    assert_eq!(found.seat_tile, Some([30, 30]));
    let obs = detail(&session, true)?;
    assert_eq!(obs.great_projects.len(), 1, "hidden place stays hidden");

    let total = |key: &str| {
        obs.breakdowns
            .iter()
            .find(|b| b.label_key == key)
            .map(|b| b.total)
    };
    assert_eq!(total("province.population"), Some(obs.population));
    assert_eq!(total("province.tax_base"), Some(obs.tax_base));
    assert_eq!(total("province.capacity"), Some(500.0));
    assert_eq!(total("province.infra"), Some(900.0));
    Ok(())
}

/// `RC15-5C-16`: the static fallback map (no live places) never pins secret places.
#[test]
fn rc15_5c_16_static_fallback_hides_secret_places() -> TestRes {
    let gd = shared_gd()?;
    let secrets: Vec<u32> = gd
        .places
        .iter()
        .filter(|(_, _, p)| p.kind == "secret")
        .map(|(_, _, p)| p.id)
        .collect();
    let (session, db) = (SessionState::default(), WorldDb::default());
    let view = snap((&session, &db, Some(&gd), true), "sect_realms", "en", &[]);
    assert_eq!(view.places.len(), gd.places.len() - secrets.len());
    assert!(view.places.iter().all(|p| !secrets.contains(&p.id)));
    let famous = |p: &MapPlacePin| p.is_famous == (p.kind == "famous");
    assert!(view.places.iter().all(famous));
    Ok(())
}

/// `RC15-5C-22` + `RC15-5C-29`: every BCP-47 form of a language picks the same text.
#[test]
fn rc15_5c_22_and_29_locale_families_across_views() -> TestRes {
    let gd = shared_gd()?;
    let (session, db) = load_y200()?;
    let texts = |locale: &str| -> [String; 4] {
        let settings = SettingsView {
            locale: locale.to_owned(),
            ..SettingsView::default()
        };
        let tip = build_tooltip_detail_for("no_such_key", &settings, None, true, &db, Some(&gd));
        let legends = build_world_legends(1202, locale, &db);
        let wiki = build_wiki_index(Some("dao_do"), Some("glossary"), locale, Some(&gd));
        let out = snap(
            (&session, &db, Some(&gd), true),
            "sect_realms",
            locale,
            &["p5267"],
        );
        [
            tip.subtitle.unwrap_or_default(),
            legends.eras[0].summary.clone(),
            format!("{:?}", wiki.entries),
            out.outliner_items[0].subtitle.clone().unwrap_or_default(),
        ]
    };
    let (en, vi, zh) = (texts("en"), texts("vi"), texts("zh_CN"));
    assert_eq!(texts("vi-VN"), vi);
    assert_eq!(texts("zh-CN"), zh);
    assert_eq!(texts("zh-Hans"), zh);
    for i in 0..4 {
        let differ = en[i] != vi[i] && en[i] != zh[i] && vi[i] != zh[i];
        assert!(differ, "text {i}: {en:?}");
    }
    Ok(())
}

/// `RC15-5C-23` + `IC-W15-M4-06`: a pinned companion tie keeps its category and target sect.
#[test]
fn rc15_5c_23_pinned_companion_tie_category() -> TestRes {
    let (session, mut db) = mk_world();
    add_traveler(&mut db, 2, json!({}));
    if let Some(p) = db.people.get_mut(pid(2)) {
        p.sect_id = Some("s9".to_owned());
    }
    let add = |db: &mut WorldDb, n: u32, pin: Value| -> TestRes {
        db.upsert_tie(
            TieId::from_u32(n).ok_or("tie id")?,
            TieRecord {
                id: format!("t{n}"),
                a: "p1".into(),
                b: "p2".into(),
                pin: Some(pin),
                ..TieRecord::default()
            },
        );
        Ok(())
    };
    add(&mut db, 1, json!({"companion": true}))?;
    let row = |db: &WorldDb| build_relationships(Some("p1"), &session, db).ties[0].clone();
    let r = row(&db);
    assert!(r.pinned && !r.has_conflicting_pin);
    assert_eq!(
        (r.category.as_str(), r.label.as_str()),
        ("companion", "companion")
    );
    assert_eq!(r.target_sect_id.as_deref(), Some("s9"));
    add(&mut db, 1, json!({"dao_lu": true, "ket_nghia": true}))?;
    assert!(row(&db).has_conflicting_pin);
    Ok(())
}

/// `RC15-5C-24` + `RC15-5C-32`: host summary keeps v1 wake prefs; the province list counts only
/// places the player knows.
#[test]
fn rc15_5c_24_and_32_wake_prefs_and_province_place_count() {
    let (session, db) = mk_world();
    let mut host = SimHost::new(7);
    host.install_world_state(1202, 0, 7, 7, db, false);
    *host.session_mut() = session;
    assert!(host.world_summary().retreat_wake_on_event, "default is on");
    let v1_keys = [
        "quest_deadline",
        "watched_auction",
        "upkeep_shortfall",
        "heart_demon",
        "open_secret_realm",
    ];
    for k in v1_keys {
        host.session_mut()
            .retreat_wake_prefs
            .insert(k.to_owned(), false);
    }
    assert!(!host.world_summary().retreat_wake_on_event);
    host.session_mut()
        .retreat_wake_prefs
        .insert("heart_demon".to_owned(), true);
    assert!(host.world_summary().retreat_wake_on_event);

    assert_eq!(host.province_list(0, 10).rows[0].place_count, 2);
    host.session_mut()
        .knowledge
        .insert("places".into(), json!(["l1", "l2", "l3"]));
    assert_eq!(host.province_list(0, 10).rows[0].place_count, 3);
}

/// `RC15-5C-25`: v1's four Grand-Sim lens slugs map to their nearest v2 lens.
#[test]
fn rc15_5c_25_grand_sim_lens_aliases() {
    let (session, db) = mk_world();
    let s = (&session, &db, None, false);
    for (raw, want) in [
        ("live_dramas", "calamity"),
        ("titans_relics", "great_projects"),
        ("legacy_ruins", "danger_beasts"),
        ("market_auctions", "trade_routes"),
        ("nonsense", "sect_realms"),
    ] {
        assert_eq!(snap(s, raw, "en", &[]).lens, want);
    }
}

/// `RC15-5C-26`: closed arcs drop out in any letter case; mortals see only arcs they know of.
#[test]
fn rc15_5c_26_observer_arcs_state_case_and_mortal_gate() {
    let (session, mut db) = mk_world();
    add_traveler(&mut db, 2, json!({}));
    add_traveler(&mut db, 3, json!({}));
    if let Some(p) = db.people.get_mut(pid(3)) {
        p.attitude = Some(json!(0));
    }
    let mut arcs = OrdMap::new();
    arcs.insert(
        "arcs".to_owned(),
        json!([
            {"arc_id": "a_known", "lead_a": "p2", "state": "ACTIVE"},
            {"arc_id": "a_unknown", "lead_a": "p3", "state": "ACTIVE"},
            {"arc_id": "a_done", "lead_a": "p2", "state": "RESOLVED"},
            {"arc_id": "a_fallback", "lead_a": "p2", "state": "FALLBACK_RESOLVED"}
        ]),
    );
    db.world.w_npc_arcs = Some(arcs);
    let ids = |observer_mode: bool| -> Vec<String> {
        let dash = dashboard(&db, observer_mode, Some(&session));
        dash.arcs.into_iter().map(|a| a.id).collect()
    };
    assert_eq!(ids(false), vec!["a_known"]);
    let mut all = ids(true);
    all.sort();
    assert_eq!(all, vec!["a_known", "a_unknown"]);
}

/// `RC15-5C-21` + `RC15-5C-30`: unknown codex entries hide title and lore; a v1 `template`-only
/// item still reveals its entry.
#[test]
fn rc15_5c_21_and_30_codex_masks_unknown_entries() -> TestRes {
    let gd = shared_gd()?;
    let (session, mut db) = mk_world();
    let codex = |db: &WorldDb, locale: &str| -> CodexStateView {
        build_codex_state_with_locale(&session, db, Some(&gd), locale)
    };
    let en = codex(&db, "en");
    for book in ["recipes", "techniques", "items"] {
        let mut rows = en
            .entries
            .iter()
            .filter(|e| e.book == book && e.state == "unknown")
            .peekable();
        assert!(rows.peek().is_some(), "{book} has unknown rows");
        assert!(rows.all(|e| e.title == "???" && e.summary.is_empty()));
    }
    let zh = codex(&db, "zh-CN");
    assert!(zh.entries.iter().any(|e| e.title == "？？？"));

    let (_, key, def) = gd.items_herbs.herbs.iter().next().ok_or("herb")?;
    let state = |db: &WorldDb| {
        codex(db, "en")
            .entries
            .iter()
            .find(|e| e.entry_id == format!("herb:{key}"))
            .map(|e| (e.state.clone(), e.title.clone()))
    };
    assert_eq!(state(&db).map(|s| s.0).as_deref(), Some("unknown"));
    let iid = sim_core::ItemId::from_u32(1).ok_or("item id")?;
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some("p1".into()),
            kind: Some("herb".into()),
            template: Some(json!(key)),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    assert_eq!(state(&db), Some(("known".to_owned(), def.name.clone())));
    Ok(())
}

/// `RC15-5C-34` + `RC15-5C-37`: a hidden abode has no map tile, and an NPC inside a secret realm
/// has no location in Mortal play.
#[test]
fn rc15_5c_34_and_37_hidden_abode_tile_and_npc_location() -> TestRes {
    let (session, mut db) = mk_world();
    let place_of = |db: &mut WorldDb, abode: &str| {
        if let Some(p) = db.people.get_mut(pid(1)) {
            p.abode_slot = Some(json!({"place_id": abode, "tile": [40, 40]}));
        }
        snap((&session, db, None, false), "sect_realms", "en", &[]).abode_tile
    };
    assert_eq!(place_of(&mut db, "l2"), Some([20, 20]));
    assert_eq!(place_of(&mut db, "l4"), None);

    add_traveler(&mut db, 2, json!({}));
    let loc = |db: &WorldDb| {
        build_character_detail(Some("p2"), &session, db, None)
            .map(|c| (c.location_id, c.location_name))
            .ok_or("p2 view")
    };
    assert_eq!(
        loc(&db)?,
        (Some("l2".to_owned()), Some("Known Town".to_owned()))
    );
    if let Some(p) = db.people.get_mut(pid(2)) {
        p.location_id = Some("l4".to_owned());
    }
    assert_eq!(loc(&db)?, (None, None));
    Ok(())
}
