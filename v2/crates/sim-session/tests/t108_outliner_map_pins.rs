//! Wave 4A `T-108` regression tests:
//! - True `abode_place_name`, `abode_place_id`, `abode_eta_seasons`, `sect_seat_tile`,
//!   `sect_seat_name`, and `sect_seat_eta_seasons` on `MapSnapshotView`
//! - Beast, insect colony, abode/GP/sect/province work pins, real quest stage pips,
//!   person `alive`/`attitude`/`urgent`/`portrait_path`, strict Mortal FoW, and server route-graph ETAs

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{Command, FrontendBlock, Reply, WireRequest};
use sim_core::{PersonId, PlaceId, ProvinceId, SectId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, PersonRecord, PlaceRecord, ProvinceRecord,
    QuestRecord, SectRecord,
};
use sim_session::host::SimHost;
use sim_session::host_views::{MapSnapshotParams, build_map_snapshot_with_watched};
use sim_session::views::world::build_sect_detail_with_data;
use sim_state::{Holder, MoneyCause, SessionState, WorldDb};

fn send_req(host: &mut SimHost, req: &WireRequest) -> Result<Reply, String> {
    let raw = serde_json::to_vec(req).map_err(|e| format!("encode req: {e}"))?;
    let out = host.post(&raw);
    serde_json::from_slice::<Reply>(&out).map_err(|e| format!("decode reply: {e}"))
}

type TestRes = Result<(), String>;

fn pid(n: u32) -> Result<PersonId, String> {
    PersonId::from_u32(n).ok_or_else(|| format!("invalid pid {n}"))
}

fn lid(n: u32) -> Result<PlaceId, String> {
    PlaceId::from_u32(n).ok_or_else(|| format!("invalid lid {n}"))
}

fn vid(n: u32) -> Result<ProvinceId, String> {
    ProvinceId::from_u32(n).ok_or_else(|| format!("invalid vid {n}"))
}

fn sid(n: u32) -> Result<SectId, String> {
    SectId::from_u32(n).ok_or_else(|| format!("invalid sid {n}"))
}

fn load_real_gd() -> Result<Arc<GameData>, String> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| format!("load GameData: {e}"))
    })
    .clone()
}

fn build_outliner_world() -> Result<(SessionState, WorldDb), String> {
    let mut db = WorldDb::new();
    let l1 = lid(1)?; // Abode place
    let l2 = lid(2)?; // Player current location (away from home)
    let l3 = lid(3)?; // Sect HQ seat
    let l4 = lid(4)?; // Quest destination
    let l99 = lid(99)?; // Hidden secret realm (must stay fogged!)
    let v1 = vid(1)?;
    let s1 = sid(1)?;
    let p_player = pid(1)?;

    // Route graph: l2 <-> l1 (1.5s), l2 <-> l3 (2.5s), l3 <-> l4 (1.2s -> total l2->l4 = 3.7s).
    db.places.insert(
        l1,
        PlaceRecord {
            id: l1.to_string(),
            name: "Cloudmist Cavern".to_owned(),
            kind: Some("town".to_owned()),
            tile: Some(json!([10, 20])),
            links: vec![PlaceLinkEntry {
                to: l2.to_string(),
                seasons: 1.5,
                ..PlaceLinkEntry::default()
            }],
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l2,
        PlaceRecord {
            id: l2.to_string(),
            name: "River Market".to_owned(),
            kind: Some("market".to_owned()),
            tile: Some(json!([30, 40])),
            links: vec![
                PlaceLinkEntry {
                    to: l1.to_string(),
                    seasons: 1.5,
                    ..PlaceLinkEntry::default()
                },
                PlaceLinkEntry {
                    to: l3.to_string(),
                    seasons: 2.5,
                    ..PlaceLinkEntry::default()
                },
            ],
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l3,
        PlaceRecord {
            id: l3.to_string(),
            name: "Jade Peak".to_owned(),
            kind: Some("great_seat".to_owned()),
            tile: Some(json!([50, 60])),
            links: vec![
                PlaceLinkEntry {
                    to: l2.to_string(),
                    seasons: 2.5,
                    ..PlaceLinkEntry::default()
                },
                PlaceLinkEntry {
                    to: l4.to_string(),
                    seasons: 1.2,
                    ..PlaceLinkEntry::default()
                },
            ],
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l4,
        PlaceRecord {
            id: l4.to_string(),
            name: "Red Gorge".to_owned(),
            kind: Some("ruin".to_owned()),
            tile: Some(json!([70, 80])),
            links: vec![PlaceLinkEntry {
                to: l3.to_string(),
                seasons: 1.2,
                ..PlaceLinkEntry::default()
            }],
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l99,
        PlaceRecord {
            id: l99.to_string(),
            name: "Hidden Void Realm".to_owned(),
            kind: Some("secret".to_owned()),
            hidden: Some(true),
            tile: Some(json!([99, 99])),
            ..PlaceRecord::default()
        },
    );
    db.provinces.insert(
        v1,
        ProvinceRecord {
            id: v1.to_string(),
            name: "Jade Valley".to_owned(),
            region_id: "r1".to_owned(),
            seat_place: Some(l3.to_string()),
            places: vec![l1.to_string(), l2.to_string(), l3.to_string()],
            buildings: Some(json!([
                { "kind": "talisman_hall", "level": 2, "state": "building", "left": 3 }
            ])),
            ..ProvinceRecord::default()
        },
    );
    db.sects.insert(
        s1,
        SectRecord {
            id: s1.to_string(),
            key: "tung_dao".to_owned(),
            name: "Tung Dao".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            hq_place_id: Some(l3.to_string()),
            works_saving: Some(json!(300.0)),
            works_due: Some(json!(1000.0)),
            ..SectRecord::default()
        },
    );

    let player = PersonRecord {
        id: p_player.to_string(),
        name: "Wanderer".to_owned(),
        is_player: true,
        alive: true,
        location_id: Some(l2.to_string()),
        home_id: Some(l1.to_string()),
        abode_grade: Some(1),
        abode_slot: Some(json!({ "place_id": "l1", "tile": [10, 20] })),
        sect_id: Some(s1.to_string()),
        sect_rank: Some("ngoai_mon".to_owned()),
        insect_colonies: Some(json!([
            {
                "id": "col_iron",
                "species_id": "thiet_khai",
                "population": 2,
                "mode": "dormant",
                "dormant": true,
                "dormant_seasons": 9
            }
        ])),
        ..PersonRecord::default()
    };
    db.upsert_person(p_player, player);
    if let Some(pl) = db.places.get_mut(l1) {
        pl.qi = Some(json!({
            "layer1": {
                "p1": {
                    "focus_array": { "level": 2, "unpaid": 1 }
                }
            }
        }));
    }

    let mut session = SessionState {
        player_id: p_player.to_string(),
        year: 200,
        season: 0,
        ..SessionState::default()
    };
    // Real Mortal FoW knowledge key (`"places"`, NOT dead `"places_discovered"`).
    session
        .knowledge
        .insert("places".to_owned(), json!(["l1", "l2", "l3", "l4"]));
    Ok((session, db))
}

#[test]
fn t108_map_snapshot_resolves_true_abode_name_and_sect_seat_tile_with_route_etas() -> TestRes {
    let gd = load_real_gd()?;
    let (session, mut db) = build_outliner_world()?;
    let frontend = FrontendBlock::default();
    let watched = sim_core::OrdMap::new();

    let snap = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: Some(&gd),
    });

    assert_eq!(snap.player_tile, Some([30, 40]));
    assert_eq!(snap.abode_tile, Some([10, 20]));
    assert_eq!(snap.abode_place_id.as_deref(), Some("l1"));
    assert_eq!(
        snap.abode_place_name.as_deref(),
        Some("Cloudmist Cavern"),
        "abode_place_name must resolve to the true abode place, never player's current location"
    );
    assert_eq!(
        snap.abode_eta_seasons,
        Some(1.5),
        "abode ETA must come from server PlaceRecord::links Dijkstra (1.5s)"
    );
    assert_eq!(snap.sect_seat_place_id.as_deref(), Some("l3"));
    assert_eq!(snap.sect_seat_name.as_deref(), Some("Jade Peak"));
    assert_eq!(snap.sect_seat_tile, Some([50, 60]));
    assert_eq!(
        snap.sect_seat_eta_seasons,
        Some(2.5),
        "sect seat ETA must come from server route graph (2.5s)"
    );

    // Move player home (`l1`): abode ETA becomes 0.0, sect seat ETA becomes l1->l2->l3 = 4.0.
    if let Some(p) = db.people.get_mut(pid(1)?) {
        p.location_id = Some("l1".to_owned());
    }
    let snap_home = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: Some(&gd),
    });
    assert_eq!(snap_home.abode_eta_seasons, Some(0.0));
    assert_eq!(snap_home.sect_seat_eta_seasons, Some(4.0));
    Ok(())
}

#[test]
fn t108_outliner_resolves_beast_colony_work_quest_pips_and_fow() -> TestRes {
    let gd = load_real_gd()?;
    let (session, mut db) = build_outliner_world()?;
    let p_beast = pid(10)?;
    let p_wild_beast = pid(11)?;
    let p_seen = pid(12)?;
    let p_unseen = pid(13)?;

    // Owned injured beast at player's sect seat `l3` (real `injured_seasons` schema).
    let owned_beast = PersonRecord {
        id: p_beast.to_string(),
        name: "Azure Crane".to_owned(),
        alive: true,
        is_beast: true,
        owner_id: Some("p1".to_owned()),
        species: Some("crane_raptor".to_owned()),
        stage: 2,
        loyalty: Some(62.0),
        injured_seasons: Some(2),
        injured_this_season: Some(true),
        location_id: Some("l3".to_owned()),
        ..PersonRecord::default()
    };
    db.upsert_person(p_beast, owned_beast);

    // Unseen wild beast — must remain masked in Mortal mode!
    db.upsert_person(
        p_wild_beast,
        PersonRecord {
            id: p_wild_beast.to_string(),
            name: "Secret Dragon".to_owned(),
            alive: true,
            is_beast: true,
            location_id: Some("l4".to_owned()),
            ..PersonRecord::default()
        },
    );

    // Seen friendly NPC at `l4` (route l2 -> l3 -> l4 = 3.7s).
    db.upsert_person(
        p_seen,
        PersonRecord {
            id: p_seen.to_string(),
            name: "Elder Lin".to_owned(),
            alive: true,
            level: 25,
            gender: Some("female".to_owned()),
            attitude: Some(json!(55)),
            location_id: Some("l4".to_owned()),
            ..PersonRecord::default()
        },
    );

    // Unseen mortal NPC — must stay masked (`???`, tile=None, eta=None).
    db.upsert_person(
        p_unseen,
        PersonRecord {
            id: p_unseen.to_string(),
            name: "Hidden Rival".to_owned(),
            alive: true,
            level: 40,
            attitude: Some(json!(-80)),
            location_id: Some("l4".to_owned()),
            ..PersonRecord::default()
        },
    );

    // Quest with string stage `"1"`, `total_stages: 3`, deadline in 1 season (`abs_season = 800`), target `l4`.
    let mut q_fields = sim_core::OrdMap::new();
    q_fields.insert("title".to_owned(), json!("Hunt the Gorge Spirit"));
    q_fields.insert("status".to_owned(), json!("active"));
    q_fields.insert("stage".to_owned(), json!("1"));
    q_fields.insert("total_stages".to_owned(), json!(3));
    q_fields.insert("deadline_season".to_owned(), json!(801));
    q_fields.insert("target_place_id".to_owned(), json!("l4"));
    db.quests.insert(
        "q1".to_owned(),
        QuestRecord {
            id: "q1".to_owned(),
            fields: q_fields,
        },
    );

    // Damaged Great Project at `l3`.
    db.great_projects.insert(
        "l3".to_owned(),
        GreatProjectRecord {
            id: "gp_jade".to_owned(),
            kind: "dan_lo".to_owned(),
            custom_name_en: Some("Jade Cauldron".to_owned()),
            place_id: "l3".to_owned(),
            province_id: "v1".to_owned(),
            stage: 2,
            seasons_left: 4,
            damaged_stage: 1,
            ..GreatProjectRecord::default()
        },
    );

    let frontend = FrontendBlock {
        outliner_pins: vec![
            "beast:p10".to_owned(),
            "p11".to_owned(),
            "colony:col_iron".to_owned(),
            "abode_work:focus_array".to_owned(),
            "gp:gp_jade".to_owned(),
            "v1:talisman_hall:0".to_owned(),
            "q1".to_owned(),
            "p12".to_owned(),
            "p13".to_owned(),
            "l99".to_owned(),
        ],
        ..FrontendBlock::default()
    };
    let watched = sim_core::OrdMap::new();
    let snap = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: Some(&gd),
    });

    let find = |id: &str| {
        snap.outliner_items
            .iter()
            .find(|e| e.pin_id == id)
            .ok_or_else(|| format!("missing outliner entry '{id}'"))
    };

    // Owned beast pin (real `injured_seasons` schema)
    let b = find("beast:p10")?;
    assert_eq!(b.kind, "beast");
    assert_eq!(b.title, "Azure Crane");
    assert_eq!(b.alive, Some(true));
    assert_eq!(b.attitude, Some(62));
    assert!(b.urgent, "injured beast must be marked urgent");
    assert_eq!(b.status_tag.as_deref(), Some("injured"));
    assert_eq!(b.seasons_left, Some(2));
    assert_eq!(b.tile, Some([50, 60]));
    assert_eq!(b.eta_seasons, Some(2.5));

    // Unseen wild beast masked (FoW)
    let wb = find("p11")?;
    assert_eq!(wb.kind, "beast");
    assert_eq!(wb.title, "???");
    assert_eq!(wb.tile, None);
    assert_eq!(wb.eta_seasons, None);

    // Insect colony pin (real dormant grace decay)
    let col = find("colony:col_iron")?;
    assert_eq!(col.kind, "colony");
    assert_eq!(col.alive, Some(true));
    assert!(col.urgent, "decaying/low-pop colony must be urgent");
    assert_eq!(col.status_tag.as_deref(), Some("decaying"));
    assert_eq!(col.place_id.as_deref(), Some("l1"));
    assert_eq!(col.eta_seasons, Some(1.5));

    // Abode work pin (real `place.qi["layer1"]["p1"]["focus_array"]` unpaid upkeep)
    let aw = find("abode_work:focus_array")?;
    assert_eq!(aw.kind, "work");
    assert_eq!(aw.stage, Some(2));
    assert_eq!(aw.stage_count, None);
    assert!(aw.urgent);
    assert_eq!(aw.status_tag.as_deref(), Some("unpaid"));
    assert_eq!(aw.eta_seasons, Some(1.5));

    // Great Project work pin (real `dan_lo` stage count from GameData)
    let gp = find("gp:gp_jade")?;
    assert_eq!(gp.kind, "work");
    assert_eq!(gp.title, "Jade Cauldron");
    assert_eq!(gp.stage, Some(2));
    let dan_lo_stages = gd
        .great_projects
        .kinds
        .get_by_key("dan_lo")
        .map(|k| k.stages.len() as i32)
        .unwrap_or(3);
    assert_eq!(gp.stage_count, Some(dan_lo_stages));
    assert_eq!(gp.seasons_left, Some(4));
    assert!(gp.urgent);
    assert_eq!(gp.status_tag.as_deref(), Some("damaged"));
    assert_eq!(gp.eta_seasons, Some(2.5));

    // Province building work pin (uncapped -> `stage_count: None`)
    let pb = find("v1:talisman_hall:0")?;
    assert_eq!(pb.kind, "work");
    assert_eq!(pb.stage, Some(2));
    assert_eq!(pb.stage_count, None);
    assert_eq!(pb.seasons_left, Some(3));
    assert_eq!(pb.status_tag.as_deref(), Some("building"));
    assert_eq!(pb.eta_seasons, Some(2.5));

    // Quest pin with real stage pips & route-graph ETA (l2 -> l3 -> l4 = 3.7s)
    let q = find("q1")?;
    assert_eq!(q.kind, "quest");
    assert_eq!(q.stage, Some(1));
    assert_eq!(q.stage_count, Some(3));
    assert_eq!(q.seasons_left, Some(1));
    assert!(q.urgent);
    assert_eq!(q.place_id.as_deref(), Some("l4"));
    assert_eq!(q.tile, Some([70, 80]));
    assert_eq!(q.eta_seasons, Some(3.7));

    // Seen person pin
    let sp = find("p12")?;
    assert_eq!(sp.kind, "person");
    assert_eq!(sp.title, "Elder Lin");
    assert_eq!(sp.alive, Some(true));
    assert_eq!(sp.attitude, Some(55));
    assert!(!sp.urgent);
    assert!(sp.portrait_path.is_some());
    assert_eq!(sp.status_tag.as_deref(), Some("friendly"));
    assert_eq!(sp.eta_seasons, Some(3.7));

    // Unseen mortal person masked (zero FoW leak)
    let up = find("p13")?;
    assert_eq!(up.kind, "person");
    assert_eq!(up.title, "???");
    assert_eq!(up.tile, None);
    assert_eq!(up.eta_seasons, None);
    assert_eq!(up.alive, None);
    assert_eq!(up.attitude, None);
    assert!(!up.urgent);

    // Hidden secret realm masked (zero FoW leak)
    let sec = find("l99")?;
    assert_eq!(sec.kind, "note");
    assert_eq!(sec.tile, None);
    assert_eq!(sec.eta_seasons, None);
    Ok(())
}

#[test]
fn t108_mortal_fow_blocks_beast_sect_seat_and_dijkstra_shortcut_leaks() -> TestRes {
    // RC-W4R3-01 (P0): blocks all 3 Mortal FoW leak vectors:
    // A: owned beast at hidden place must NOT leak `place_id`/`player_tile`/`eta`
    // B: undiscovered or hidden sect HQ must NOT leak `sect_seat_*`
    // C: Dijkstra must NOT route through hidden shortcut `l2 -> l99(0.5) -> l4(0.5)` instead of `l2 -> l4(4.0)`
    let gd = load_real_gd()?;
    let mut db = WorldDb::new();
    let l1 = lid(1)?;
    let l2 = lid(2)?;
    let l4 = lid(4)?;
    let l98 = lid(98)?;
    let l99 = lid(99)?;
    let s1 = sid(1)?;
    let p1 = pid(1)?;
    let p10 = pid(10)?;

    db.places.insert(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Town One".to_owned(),
            kind: Some("town".to_owned()),
            tile: Some(json!([10, 10])),
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Market Two".to_owned(),
            kind: Some("market".to_owned()),
            tile: Some(json!([20, 20])),
            links: vec![
                PlaceLinkEntry {
                    to: "l4".to_owned(),
                    seasons: 4.0,
                    ..PlaceLinkEntry::default()
                },
                PlaceLinkEntry {
                    to: "l99".to_owned(),
                    seasons: 0.5,
                    ..PlaceLinkEntry::default()
                },
            ],
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l4,
        PlaceRecord {
            id: "l4".to_owned(),
            name: "Town Four".to_owned(),
            kind: Some("town".to_owned()),
            tile: Some(json!([60, 60])),
            links: vec![
                PlaceLinkEntry {
                    to: "l2".to_owned(),
                    seasons: 4.0,
                    ..PlaceLinkEntry::default()
                },
                PlaceLinkEntry {
                    to: "l99".to_owned(),
                    seasons: 0.5,
                    ..PlaceLinkEntry::default()
                },
            ],
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l98,
        PlaceRecord {
            id: "l98".to_owned(),
            name: "Undiscovered Ruin HQ".to_owned(),
            kind: Some("ruin".to_owned()),
            tile: Some(json!([40, 40])),
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        l99,
        PlaceRecord {
            id: "l99".to_owned(),
            name: "Hidden Secret Shortcut".to_owned(),
            kind: Some("secret".to_owned()),
            hidden: Some(true),
            tile: Some(json!([30, 30])),
            links: vec![
                PlaceLinkEntry {
                    to: "l2".to_owned(),
                    seasons: 0.5,
                    ..PlaceLinkEntry::default()
                },
                PlaceLinkEntry {
                    to: "l4".to_owned(),
                    seasons: 0.5,
                    ..PlaceLinkEntry::default()
                },
            ],
            ..PlaceRecord::default()
        },
    );
    db.sects.insert(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            key: "sec_ruin".to_owned(),
            name: "Ruin Sect".to_owned(),
            kind: Some("minor".to_owned()),
            status: Some("active".to_owned()),
            hq_place_id: Some("l98".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Player".to_owned(),
            is_player: true,
            alive: true,
            location_id: Some("l2".to_owned()),
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("ngoai_mon".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p10,
        PersonRecord {
            id: "p10".to_owned(),
            name: "Hidden Crane".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some("p1".to_owned()),
            loyalty: Some(80.0),
            location_id: Some("l99".to_owned()),
            ..PersonRecord::default()
        },
    );

    let mut session = SessionState {
        player_id: "p1".to_owned(),
        year: 200,
        season: 0,
        ..SessionState::default()
    };
    session
        .knowledge
        .insert("places".to_owned(), json!(["l1", "l2", "l4"]));

    let frontend = FrontendBlock {
        outliner_pins: vec!["beast:p10".to_owned(), "l4".to_owned()],
        ..FrontendBlock::default()
    };
    let watched = sim_core::OrdMap::new();

    // Mortal mode: undiscovered HQ `l98` + hidden beast `l99` + hidden shortcut `l99`.
    let snap = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: Some(&gd),
    });
    let beast = snap
        .outliner_items
        .iter()
        .find(|e| e.pin_id == "beast:p10")
        .ok_or("missing beast:p10")?;
    assert_eq!(
        beast.place_id, None,
        "Leak A: fogged owned beast must not leak place_id"
    );
    assert_eq!(
        beast.tile, None,
        "Leak A: fogged owned beast must not substitute player_tile"
    );
    assert_eq!(
        beast.eta_seasons, None,
        "Leak A: fogged owned beast must not leak ETA"
    );

    assert_eq!(
        snap.sect_seat_place_id, None,
        "Leak B: undiscovered ruin HQ must stay masked"
    );
    assert_eq!(snap.sect_seat_name, None);
    assert_eq!(snap.sect_seat_tile, None);
    assert_eq!(snap.sect_seat_eta_seasons, None);

    let l4_pin = snap
        .outliner_items
        .iter()
        .find(|e| e.pin_id == "l4")
        .ok_or("missing l4 pin")?;
    assert_eq!(
        l4_pin.eta_seasons,
        Some(4.0),
        "Leak C: Dijkstra must ignore hidden shortcut l99 and take visible 4.0s road"
    );

    // Observer mode reveals non-hidden undiscovered `l98`, while still hiding `hidden: Some(true)` `l99`!
    let snap_obs = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: true,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: Some(&gd),
    });
    assert_eq!(snap_obs.sect_seat_place_id.as_deref(), Some("l98"));
    assert_eq!(snap_obs.sect_seat_tile, Some([40, 40]));

    if let Some(s) = db.sects.get_mut(s1) {
        s.hq_place_id = Some("l99".to_owned());
    }
    let snap_hid = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: true,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: Some(&gd),
    });
    assert_eq!(
        snap_hid.sect_seat_place_id, None,
        "hidden:true HQ must stay masked"
    );
    assert_eq!(snap_hid.sect_seat_tile, None);
    Ok(())
}

#[test]
fn t108_quest_pin_handles_empty_stage_place_id_terminal_status_l10n_and_ownership() -> TestRes {
    // RC-W4R3-05: empty stage `place_id: ""` falls through to quest-level `target_place_id`,
    // terminal status never flips to urgent, template/localized title used, foreign quests masked.
    let gd = load_real_gd()?;
    let (session, mut db) = build_outliner_world()?;
    let tpl_id = gd
        .quest_templates
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no quest template in GameData")?;

    let mut q_real = sim_core::OrdMap::new();
    q_real.insert("person_id".to_owned(), json!("p1"));
    q_real.insert("template_id".to_owned(), json!(tpl_id));
    q_real.insert("stage".to_owned(), json!(0));
    q_real.insert(
        "stages".to_owned(),
        json!([{ "kind": "craft", "place_id": "", "target_id": "" }]),
    );
    q_real.insert("target_place_id".to_owned(), json!("l4"));
    q_real.insert("status".to_owned(), json!("active"));
    q_real.insert("deadline_season".to_owned(), json!(805));
    db.quests.insert(
        "q_real".to_owned(),
        QuestRecord {
            id: "q_real".to_owned(),
            fields: q_real,
        },
    );

    let mut q_done = sim_core::OrdMap::new();
    q_done.insert("person_id".to_owned(), json!("p1"));
    q_done.insert("title".to_owned(), json!("Finished Errand"));
    q_done.insert("status".to_owned(), json!("completed"));
    q_done.insert("deadline_season".to_owned(), json!(800));
    db.quests.insert(
        "q_done".to_owned(),
        QuestRecord {
            id: "q_done".to_owned(),
            fields: q_done,
        },
    );

    let mut q_foreign = sim_core::OrdMap::new();
    q_foreign.insert("person_id".to_owned(), json!("p99"));
    q_foreign.insert("title".to_owned(), json!("Secret NPC Plot"));
    q_foreign.insert("target_place_id".to_owned(), json!("l4"));
    q_foreign.insert("status".to_owned(), json!("active"));
    db.quests.insert(
        "q_foreign".to_owned(),
        QuestRecord {
            id: "q_foreign".to_owned(),
            fields: q_foreign,
        },
    );

    let frontend = FrontendBlock {
        outliner_pins: vec![
            "q_real".to_owned(),
            "q_done".to_owned(),
            "q_foreign".to_owned(),
        ],
        ..FrontendBlock::default()
    };
    let watched = sim_core::OrdMap::new();
    let snap = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: Some(&gd),
    });

    let qr = snap
        .outliner_items
        .iter()
        .find(|e| e.pin_id == "q_real")
        .ok_or("missing q_real")?;
    assert_eq!(qr.place_id.as_deref(), Some("l4"));
    assert_eq!(qr.tile, Some([70, 80]));
    assert_eq!(qr.eta_seasons, Some(3.7));
    assert_ne!(qr.title, "q_real", "must localize or resolve template name");

    let qd = snap
        .outliner_items
        .iter()
        .find(|e| e.pin_id == "q_done")
        .ok_or("missing q_done")?;
    assert!(!qd.urgent, "completed quest must never be urgent");
    assert_eq!(qd.status_tag.as_deref(), Some("completed"));

    let qf = snap
        .outliner_items
        .iter()
        .find(|e| e.pin_id == "q_foreign")
        .ok_or("missing q_foreign")?;
    assert_eq!(qf.kind, "note");
    assert_eq!(qf.place_id, None);
    assert_eq!(qf.tile, None);
    Ok(())
}

#[test]
fn t108_outliner_pins_read_real_beast_colony_and_abode_work_runtime_state() -> TestRes {
    // RC-W4R3-06: zero fabricated `extras` keys — driven by live runtime fields & commands!
    let gd = load_real_gd()?;
    let (session, mut db) = build_outliner_world()?;
    let p1 = pid(1)?;
    let p10 = pid(10)?;
    let l1 = lid(1)?;

    // 1. Real injured beast -> then healed via live `BeastColonyOp { op: "tend_beast" }`.
    db.upsert_person(
        p10,
        PersonRecord {
            id: "p10".to_owned(),
            name: "Azure Crane".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some("p1".to_owned()),
            species: Some("crane_raptor".to_owned()),
            stage: 2,
            loyalty: Some(65.0),
            injured_seasons: Some(2),
            injured_this_season: Some(true),
            location_id: Some("l3".to_owned()),
            ..PersonRecord::default()
        },
    );
    // 2. `Value::Object` insect colony with `"active": true`, plus standing formation & Layer-1 works ONLY in `place.qi`.
    if let Some(p) = db.people.get_mut(p1) {
        p.beasts = vec![json!("p10")];
        p.insect_colonies = Some(json!({
            "col_obj": {
                "id": "col_obj",
                "species_id": "thiet_khai",
                "count": 20,
                "population": 20,
                "mode": "maintain",
                "active": true,
                "dormant": false,
                "dormant_seasons": 0
            }
        }));
        p.formations = Some(json!({ "tu_linh": { "level": 1 } }));
    }
    if let Some(pl) = db.places.get_mut(l1) {
        pl.qi = Some(json!({
            "abode": { "grade": 1, "dormant": ["w:tended_abode"] },
            "layer1": {
                "p1": {
                    "focus_array": { "level": 1, "unpaid": 1 },
                    "tended_abode": { "level": 2, "unpaid": 0 }
                }
            }
        }));
    }
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger
        .mint(&Holder::Player, 500.0, &MoneyCause::Custom("seed".into()))
        .map_err(|e| e.to_string())?;

    let frontend = FrontendBlock {
        outliner_pins: vec![
            "beast:p10".to_owned(),
            "colony:col_obj".to_owned(),
            "abode_work:focus_array".to_owned(),
            "abode_work:tended_abode".to_owned(),
            "abode_work:tu_linh".to_owned(),
        ],
        ..FrontendBlock::default()
    };
    let watched = sim_core::OrdMap::new();
    let snap = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: Some(&gd),
    });
    fn find<'a>(
        s: &'a sim_api::MapSnapshotView,
        id: &str,
    ) -> Result<&'a sim_api::OutlinerEntry, String> {
        s.outliner_items
            .iter()
            .find(|e| e.pin_id == id)
            .ok_or_else(|| format!("missing {id}"))
    }

    let b = find(&snap, "beast:p10")?;
    assert!(b.urgent && b.status_tag.as_deref() == Some("injured") && b.seasons_left == Some(2));

    let col = find(&snap, "colony:col_obj")?;
    assert_eq!(col.kind, "colony");
    assert_eq!(col.status_tag.as_deref(), Some("deployed"));
    assert!(!col.urgent);

    let fa = find(&snap, "abode_work:focus_array")?;
    assert_eq!(fa.kind, "work");
    assert_eq!(fa.stage, Some(1));
    assert_eq!(fa.stage_count, None);
    assert!(fa.urgent && fa.status_tag.as_deref() == Some("unpaid"));
    assert!(fa.seasons_left.is_some());

    let ta = find(&snap, "abode_work:tended_abode")?;
    assert_eq!(ta.kind, "work");
    assert_eq!(ta.stage, Some(2));
    assert!(!ta.urgent && ta.status_tag.as_deref() == Some("dormant"));

    let fm = find(&snap, "abode_work:tu_linh")?;
    assert_eq!(fm.kind, "work");
    assert_eq!(fm.stage, Some(1));

    // Tend beast via real `BeastColonyOp` -> heals `injured_seasons` & clears `urgent`!
    let mut host = SimHost::new(88);
    host.attach_game_data(Arc::clone(&gd));
    host.install_world_state(200, 0, 88, 1, db, false);
    host.session_mut().knowledge = session.knowledge.clone();
    let rep = send_req(
        &mut host,
        &WireRequest::Command {
            command: Command::BeastColonyOp {
                op: "tend_beast".to_owned(),
                entity_id: "p10".to_owned(),
                target_id: None,
                value_i32: None,
                value_bool: None,
                material_ids: Vec::new(),
            },
            locale: None,
        },
    )?;
    assert!(
        matches!(rep, Reply::ActionAck { .. }),
        "tend_beast failed: {rep:?}"
    );
    let snap2 = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: host.session(),
        db: host.db(),
        game_data: Some(&gd),
    });
    let b2 = find(&snap2, "beast:p10")?;
    assert!(!b2.urgent && b2.status_tag.as_deref() == Some("active"));
    Ok(())
}

#[test]
fn t108_town_residence_resolves_abode_anchor_without_breaking_fogged_slot() -> TestRes {
    // RC-W4R3-07: live `Command::AbodeOp { op: "take_residence" }` leaves `abode_grade: None`
    // and `abode_slot: None`; `MapSnapshotView` must resolve home anchor while keeping fogged
    // `abode_slot` strictly suppressed (`RC15-5C-34`).
    let gd = load_real_gd()?;
    let (session, mut db) = build_outliner_world()?;
    let p1 = pid(1)?;
    if let Some(p) = db.people.get_mut(p1) {
        p.location_id = Some("l1".to_owned());
        p.home_id = None;
        p.abode_grade = None;
        p.abode_slot = None;
    }
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger
        .mint(&Holder::Player, 1_000.0, &MoneyCause::Custom("seed".into()))
        .map_err(|e| e.to_string())?;

    let mut host = SimHost::new(91);
    host.attach_game_data(Arc::clone(&gd));
    host.install_world_state(200, 0, 91, 1, db, false);
    host.session_mut().knowledge = session.knowledge.clone();

    let rep = send_req(
        &mut host,
        &WireRequest::Command {
            command: Command::AbodeOp {
                op: "take_residence".to_owned(),
                place_id: Some("l1".to_owned()),
                work_id: None,
                herb_id: None,
                plot_index: None,
                seasons: Some(2),
            },
            locale: None,
        },
    )?;
    assert!(
        matches!(rep, Reply::ActionAck { .. }),
        "take_residence failed: {rep:?}"
    );
    assert_eq!(
        host.db().people.get(p1).and_then(|p| p.abode_grade),
        None,
        "op_take_residence leaves abode_grade == None"
    );

    // Move away to l2 and inspect MapSnapshotView.
    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.location_id = Some("l2".to_owned());
    }
    let frontend = FrontendBlock::default();
    let watched = sim_core::OrdMap::new();
    let snap = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: host.session(),
        db: host.db(),
        game_data: Some(&gd),
    });
    assert_eq!(snap.abode_place_id.as_deref(), Some("l1"));
    assert_eq!(snap.abode_place_name.as_deref(), Some("Cloudmist Cavern"));
    assert_eq!(snap.abode_tile, Some([10, 20]));
    assert_eq!(snap.abode_eta_seasons, Some(1.5));

    // Fogged `abode_slot` must still suppress fallback to visible `home_id` (`RC15-5C-34`).
    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.abode_slot = Some(json!({ "place_id": "l99", "tile": [99, 99] }));
    }
    let snap_fog = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: host.session(),
        db: host.db(),
        game_data: Some(&gd),
    });
    assert_eq!(snap_fog.abode_tile, None);
    assert_eq!(snap_fog.abode_place_id, None);
    Ok(())
}

#[test]
fn t108_route_eta_matches_turn_verbs_flight_speed_and_disconnected_cave_abode() -> TestRes {
    // RC-W4R3-08: realm flight speeds (54/290/400), disconnected `tiles / eff_sp`, and `0.05` link floor.
    let gd = load_real_gd()?;
    let (mut session, mut db) = build_outliner_world()?;
    let p1 = pid(1)?;
    let l5 = lid(5)?;
    let l10 = lid(10)?;

    // Adjust l3->l4 to 1.5s so l2->l3(2.5)->l4(1.5) == 4.0s total.
    if let Some(pl) = db.places.get_mut(lid(3)?)
        && let Some(lk) = pl.links.iter_mut().find(|x| x.to == "l4")
    {
        lk.seasons = 1.5;
    }
    // Zero-cost link l2 -> l5 (`seasons: 0.0` -> floored at `0.05` -> rounds to `0.1`).
    if let Some(pl) = db.places.get_mut(lid(2)?) {
        pl.links.push(PlaceLinkEntry {
            to: "l5".to_owned(),
            seasons: 0.0,
            ..PlaceLinkEntry::default()
        });
    }
    db.places.insert(
        l5,
        PlaceRecord {
            id: "l5".to_owned(),
            name: "Adjacent Gate".to_owned(),
            kind: Some("town".to_owned()),
            tile: Some(json!([31, 40])),
            ..PlaceRecord::default()
        },
    );
    // Disconnected cave abode `l10` exactly 54 tiles east of `l2` (`[30, 40]` -> `[84, 40]`).
    db.places.insert(
        l10,
        PlaceRecord {
            id: "l10".to_owned(),
            name: "Remote Cave".to_owned(),
            kind: Some("town".to_owned()),
            tile: Some(json!([84, 40])),
            links: Vec::new(),
            ..PlaceRecord::default()
        },
    );
    if let Some(p) = db.people.get_mut(p1) {
        p.home_id = Some("l10".to_owned());
        p.abode_grade = Some(1);
        p.abode_slot = Some(json!({ "place_id": "l10", "tile": [84, 40] }));
    }
    session.knowledge.insert(
        "places".to_owned(),
        json!(["l1", "l2", "l3", "l4", "l5", "l10"]),
    );

    let frontend = FrontendBlock {
        outliner_pins: vec!["l4".to_owned(), "l5".to_owned()],
        ..FrontendBlock::default()
    };
    let watched = sim_core::OrdMap::new();
    let run_snap = |db: &WorldDb| {
        build_map_snapshot_with_watched(&MapSnapshotParams {
            year: 200,
            season: 0,
            lens: "sect_realms",
            locale: "en",
            observer_mode: false,
            frontend: &frontend,
            watched_targets: &watched,
            session: &session,
            db,
            game_data: Some(&gd),
        })
    };

    // Realm 0 (`eff_sp = 54`): connected l4 = 4.0, disconnected 54-tile cave = 1.0, 0.0 link = 0.1.
    let s0 = run_snap(&db);
    assert_eq!(s0.abode_eta_seasons, Some(1.0));
    assert_eq!(
        s0.outliner_items
            .iter()
            .find(|e| e.pin_id == "l4")
            .and_then(|e| e.eta_seasons),
        Some(4.0)
    );
    assert_eq!(
        s0.outliner_items
            .iter()
            .find(|e| e.pin_id == "l5")
            .and_then(|e| e.eta_seasons),
        Some(0.1)
    );

    // Realm 3 (`nguyen_anh`, `eff_sp = 290`): connected `4.0 * 54/290 = 0.7448 -> 0.7`.
    if let Some(p) = db.people.get_mut(p1) {
        p.realm_index = 3;
    }
    let s3 = run_snap(&db);
    assert_eq!(
        s3.outliner_items
            .iter()
            .find(|e| e.pin_id == "l4")
            .and_then(|e| e.eta_seasons),
        Some(0.7)
    );

    // Realm 4 (`hoa_than`, `eff_sp = 400`): connected `4.0 * 54/400 = 0.54 -> 0.5`, cave `54/400 = 0.135 -> 0.1`.
    if let Some(p) = db.people.get_mut(p1) {
        p.realm_index = 4;
    }
    let s4 = run_snap(&db);
    assert_eq!(
        s4.outliner_items
            .iter()
            .find(|e| e.pin_id == "l4")
            .and_then(|e| e.eta_seasons),
        Some(0.5)
    );
    assert_eq!(s4.abode_eta_seasons, Some(0.1));
    Ok(())
}

#[test]
fn t108_gp_real_stage_counts_uncapped_works_and_multi_building_per_kind_ordinal() -> TestRes {
    // RC-W4R3-12 + RC-W4R3-13: 5-stage `tu_linh_dai_tran` & 2-stage `tinh_that`,
    // `|` delimiter, and aligned per-kind ordinal `:0` / `:1` across `build_sect_works` & outliner.
    let gd = load_real_gd()?;
    let (session, mut db) = build_outliner_world()?;
    let v1 = vid(1)?;

    if let Some(pl) = db.places.get_mut(lid(3)?) {
        pl.holder = Some(json!("s1"));
    }
    if let Some(pr) = db.provinces.get_mut(v1) {
        pr.buildings = Some(json!([
            { "kind": "road", "level": 1, "state": "active" },
            { "kind": "market_hall", "level": 1, "state": "active" },
            { "kind": "market_hall", "level": 3, "state": "ruined" }
        ]));
    }
    db.great_projects.insert(
        "l3".to_owned(),
        GreatProjectRecord {
            id: "gp_tu_linh".to_owned(),
            kind: "tu_linh_dai_tran".to_owned(),
            place_id: "l3".to_owned(),
            province_id: "v1".to_owned(),
            stage: 4,
            ..GreatProjectRecord::default()
        },
    );
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "gp_tinh".to_owned(),
            kind: "tinh_that".to_owned(),
            place_id: "l1".to_owned(),
            province_id: "v1".to_owned(),
            stage: 2,
            ..GreatProjectRecord::default()
        },
    );

    // Verify `build_sect_works` emits per-kind ordinal `v1:market_hall:0` (NOT overall index `:1`!).
    let sv = build_sect_detail_with_data(Some("s1"), &session, &db, Some(&gd)).ok_or("sv")?;
    assert!(
        sv.works.iter().any(|w| w.id == "v1:market_hall:0"),
        "build_sect_works must emit per-kind ordinal :0: {:?}",
        sv.works
    );

    let frontend = FrontendBlock {
        outliner_pins: vec![
            "gp:gp_tu_linh".to_owned(),
            "gp:gp_tinh".to_owned(),
            "v1|road".to_owned(),
            "v1:market_hall:0".to_owned(),
            "v1:market_hall:1".to_owned(),
        ],
        ..FrontendBlock::default()
    };
    let watched = sim_core::OrdMap::new();
    let snap = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: Some(&gd),
    });
    let find = |id: &str| {
        snap.outliner_items
            .iter()
            .find(|e| e.pin_id == id)
            .ok_or_else(|| format!("missing {id}"))
    };

    let gp5 = find("gp:gp_tu_linh")?;
    assert_eq!(gp5.stage, Some(4));
    assert_eq!(gp5.stage_count, Some(5));
    assert_eq!(gp5.subtitle.as_deref(), Some("Stage 4/5"));

    let gp2 = find("gp:gp_tinh")?;
    assert_eq!(gp2.stage, Some(2));
    assert_eq!(gp2.stage_count, Some(2));
    assert_eq!(gp2.subtitle.as_deref(), Some("Stage 2/2"));

    let road = find("v1|road")?;
    assert_eq!(road.kind, "work");
    assert_eq!(road.stage, Some(1));
    assert_eq!(road.stage_count, None);

    let mh0 = find("v1:market_hall:0")?;
    assert_eq!(mh0.stage, Some(1));
    assert_eq!(mh0.status_tag.as_deref(), Some("active"));
    assert!(!mh0.urgent);

    let mh1 = find("v1:market_hall:1")?;
    assert_eq!(mh1.stage, Some(0));
    assert_eq!(mh1.status_tag.as_deref(), Some("damaged"));
    assert!(mh1.urgent);
    Ok(())
}
