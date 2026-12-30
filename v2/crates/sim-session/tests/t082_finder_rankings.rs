//! Wave 4A `T-082` integration tests: Character Finder & Rankings server-side sort/pagination,
//! `known_only`, `location_filter`, post-slice projection, `subject_rank` past 500,
//! `SectHegemonyDto`, ascended `hoa_than` exclusion, and wire backward compatibility.

use serde_json::json;
use sim_api::{RankingsView, Reply, SectHegemonyDto, ViewReq, WireRequest};
use sim_core::{OrdMap, PersonId, PlaceId, ProvinceId, SectId, TieId};
use sim_data::{PersonRecord, PlaceRecord, ProvinceRecord, RatingRecord, SectRecord, TieRecord};
use sim_session::SimHost;
use sim_session::views::observer_god::{CharacterFinderQuery, build_character_finder_for};
use sim_session::views::world::{RankingsQuery, build_rankings_query};
use sim_state::{Holder, MoneyCause, SessionState, WorldDb};

type TestRes = Result<(), String>;

fn pid(n: u32) -> PersonId {
    PersonId::from_u32(n).unwrap_or_else(|| PersonId::from_u32(1).unwrap_or_else(|| loop {}))
}

fn sid(n: u32) -> SectId {
    SectId::from_u32(n).unwrap_or_else(|| SectId::from_u32(1).unwrap_or_else(|| loop {}))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::from_u32(n).unwrap_or_else(|| PlaceId::from_u32(1).unwrap_or_else(|| loop {}))
}

fn vid(n: u32) -> ProvinceId {
    ProvinceId::from_u32(n).unwrap_or_else(|| ProvinceId::from_u32(1).unwrap_or_else(|| loop {}))
}

fn make_cultivator(
    n: u32,
    name: &str,
    realm: i64,
    age: f64,
    sect: Option<&str>,
    loc: Option<&str>,
    memories: usize,
) -> (PersonId, PersonRecord) {
    let id = pid(n);
    let mut mems = Vec::with_capacity(memories);
    for idx in 0..memories {
        mems.push(json!({ "id": format!("m_{n}_{idx}") }));
    }
    let rec = PersonRecord {
        id: id.to_string(),
        name: name.to_owned(),
        alive: true,
        realm_index: realm,
        stage: 1,
        level: realm * 10 + 5,
        age,
        sect_id: sect.map(str::to_owned),
        location_id: loc.map(str::to_owned),
        memories: mems,
        ..PersonRecord::default()
    };
    (id, rec)
}

fn insert_rating(
    db: &mut WorldDb,
    person_id: &str,
    base: f64,
    offset: f64,
    prev: Option<f64>,
    n: i64,
) {
    db.ratings.insert(
        person_id.to_owned(),
        RatingRecord {
            base: Some(base),
            offset: Some(offset),
            prev,
            n: Some(n),
            state: Some("active".to_owned()),
            ..RatingRecord::default()
        },
    );
}

#[test]
fn t082_character_finder_server_side_sort_by_and_sort_dir_across_pages() -> TestRes {
    let mut db = WorldDb::new();
    let people = [
        (1, "Đường Mặc", 2, 120.0, 5, 1800.0, 20.0),
        (2, "Ánh Tuyết", 4, 820.0, 1, 4200.0, 5.0),
        (3, "Bạch Vân", 3, 45.0, 12, 2600.0, 90.0),
        (4, "Cổ Phong", 1, 310.0, 8, 1200.0, 15.0),
        (5, "Zhi Lin", 3, 210.0, 3, 3100.0, 45.0),
    ];
    for (n, name, realm, age, mems, rating, mom) in people {
        let (id, mut rec) = make_cultivator(n, name, realm, age, None, None, mems);
        rec.extras.insert("momentum_score".to_owned(), json!(mom));
        db.upsert_person(id, rec);
        insert_rating(
            &mut db,
            &id.to_string(),
            rating,
            0.0,
            Some(rating - 10.0),
            10,
        );
    }

    // Sort by age ascending, paginated 2 at a time — global order must hold across pages.
    let q_age_p1 = CharacterFinderQuery {
        alive_only: true,
        offset: 0,
        limit: 2,
        sort_by: Some("age"),
        sort_dir: Some("asc"),
        ..CharacterFinderQuery::default()
    };
    let q_age_p2 = CharacterFinderQuery {
        offset: 2,
        ..q_age_p1.clone()
    };
    let p1 = build_character_finder_for(&q_age_p1, &db, None, true, None);
    let p2 = build_character_finder_for(&q_age_p2, &db, None, true, None);
    assert_eq!(p1.total, 5);
    let ids: Vec<&str> = p1
        .rows
        .iter()
        .chain(p2.rows.iter())
        .map(|r| r.person_id.as_str())
        .collect();
    assert_eq!(ids, vec!["p3", "p1", "p5", "p4"]);

    // Sort by memories descending.
    let mem_view = build_character_finder_for(
        &CharacterFinderQuery {
            alive_only: true,
            offset: 0,
            limit: 5,
            sort_by: Some("memories"),
            sort_dir: Some("desc"),
            ..CharacterFinderQuery::default()
        },
        &db,
        None,
        true,
        None,
    );
    let mem_ids: Vec<&str> = mem_view.rows.iter().map(|r| r.person_id.as_str()).collect();
    assert_eq!(mem_ids, vec!["p3", "p4", "p1", "p5", "p2"]);

    // Sort by rising/momentum descending.
    let rise_view = build_character_finder_for(
        &CharacterFinderQuery {
            alive_only: true,
            offset: 0,
            limit: 5,
            sort_by: Some("rising"),
            sort_dir: None,
            ..CharacterFinderQuery::default()
        },
        &db,
        None,
        true,
        None,
    );
    let rise_ids: Vec<&str> = rise_view
        .rows
        .iter()
        .map(|r| r.person_id.as_str())
        .collect();
    assert_eq!(rise_ids, vec!["p3", "p5", "p1", "p4", "p2"]);

    // Sort by name defaults to ascending diacritic-folded order (Anh < Bach < Co < Duong < Zhi).
    let name_view = build_character_finder_for(
        &CharacterFinderQuery {
            alive_only: true,
            offset: 0,
            limit: 5,
            sort_by: Some("name"),
            sort_dir: None,
            ..CharacterFinderQuery::default()
        },
        &db,
        None,
        true,
        None,
    );
    let name_ids: Vec<&str> = name_view
        .rows
        .iter()
        .map(|r| r.person_id.as_str())
        .collect();
    assert_eq!(name_ids, vec!["p2", "p3", "p4", "p1", "p5"]);
    Ok(())
}

#[test]
fn t082_character_finder_known_only_and_location_filter_fow() -> TestRes {
    let mut db = WorldDb::new();
    db.places.insert(
        lid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Azure Market".to_owned(),
            kind: Some("town".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        lid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Mist Cave".to_owned(),
            kind: Some("secret".to_owned()),
            hidden: Some(true),
            ..PlaceRecord::default()
        },
    );

    let (p1, mut r1) = make_cultivator(1, "Player", 1, 25.0, Some("s1"), Some("l1"), 0);
    r1.is_player = true;
    r1.met_list = vec![json!("p3")];
    let (p2, r2) = make_cultivator(2, "Colocated Peer", 1, 30.0, None, Some("l1"), 0);
    let (p3, r3) = make_cultivator(3, "Met Friend", 2, 60.0, None, Some("l2"), 0);
    let (p4, r4) = make_cultivator(4, "Unknown Hermit", 3, 200.0, None, Some("l2"), 0);
    let (p5, r5) = make_cultivator(5, "Sect Elder", 3, 180.0, Some("s1"), None, 0);
    let (p6, r6) = make_cultivator(6, "Tied Rival", 2, 90.0, None, None, 0);
    for (id, rec) in [(p1, r1), (p2, r2), (p3, r3), (p4, r4), (p5, r5), (p6, r6)] {
        db.upsert_person(id, rec);
    }
    let tid = TieId::from_u32(1).ok_or("tid")?;
    db.upsert_tie(
        tid,
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p6".to_owned(),
            ..TieRecord::default()
        },
    );

    let mut sess = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    sess.knowledge.insert("places".to_owned(), json!(["l1"]));

    // Mortal `known_only = true` excludes Unknown Hermit (p4) while keeping self/colocated/met/sect/tied.
    let mortal_known = build_character_finder_for(
        &CharacterFinderQuery {
            alive_only: true,
            offset: 0,
            limit: 50,
            known_only: true,
            ..CharacterFinderQuery::default()
        },
        &db,
        Some(&sess),
        false,
        None,
    );
    let mortal_ids: Vec<&str> = mortal_known
        .rows
        .iter()
        .map(|r| r.person_id.as_str())
        .collect();
    assert_eq!(mortal_known.total, 5);
    assert!(!mortal_ids.contains(&"p4"));
    for expected in ["p1", "p2", "p3", "p5", "p6"] {
        assert!(mortal_ids.contains(&expected), "missing known {expected}");
    }

    // Mortal `location_filter = Some("l2")` sees 0 because l2 is hidden in FoW.
    let hidden_mortal = build_character_finder_for(
        &CharacterFinderQuery {
            alive_only: true,
            offset: 0,
            limit: 50,
            location_filter: Some("l2"),
            ..CharacterFinderQuery::default()
        },
        &db,
        Some(&sess),
        false,
        None,
    );
    assert_eq!(hidden_mortal.total, 0);

    // Observer sees both cultivators at l2.
    let hidden_obs = build_character_finder_for(
        &CharacterFinderQuery {
            alive_only: true,
            offset: 0,
            limit: 50,
            location_filter: Some("l2"),
            ..CharacterFinderQuery::default()
        },
        &db,
        Some(&sess),
        true,
        None,
    );
    assert_eq!(hidden_obs.total, 2);
    Ok(())
}

#[test]
fn t082_rankings_subject_rank_past_500_ascended_exclusion_and_server_sort() -> TestRes {
    let mut db = WorldDb::new();
    db.ratings.insert(
        "~season".to_owned(),
        RatingRecord {
            n: Some(4808),
            ..RatingRecord::default()
        },
    );

    // Seed 620 rated cultivators: p1..p620 with monotonically decreasing rating.
    // Player is p587 -> rank #587 (well past page 1 cap of 500!).
    for n in 1..=620_u32 {
        let (id, mut rec) = make_cultivator(
            n,
            &format!("Cultivator_{n:04}"),
            (n % 5) as i64,
            20.0 + f64::from(n),
            None,
            None,
            0,
        );
        if n == 587 {
            rec.is_player = true;
        }
        db.upsert_person(id, rec);
        let base = 10_000.0 - f64::from(n) * 10.0;
        insert_rating(
            &mut db,
            &id.to_string(),
            base,
            5.0,
            Some(base - 20.0),
            i64::from(n % 12),
        );
    }

    // Add an ascended Hoa Than with higher rating than everyone — MUST be excluded (`T-075`).
    let (asc_id, mut asc_rec) =
        make_cultivator(999, "Ascended Patriarch", 4, 1500.0, None, None, 0);
    asc_rec.extras.insert("ascended".to_owned(), json!(true));
    db.upsert_person(asc_id, asc_rec);
    insert_rating(&mut db, "p999", 99_999.0, 0.0, None, 50);

    let sess = SessionState {
        player_id: "p587".to_owned(),
        ..SessionState::default()
    };

    // Page 1 (`offset: 0, limit: 50`) still emits authoritative `subject_rank == Some(587)`.
    let page1 = build_rankings_query(
        &RankingsQuery {
            offset: 0,
            limit: 50,
            ..RankingsQuery::default()
        },
        Some(&sess),
        false,
        &db,
        None,
    );
    assert_eq!(page1.total, 620);
    assert_eq!(page1.rows.len(), 50);
    assert_eq!(page1.rows[0].person_id, "p1");
    assert!(!page1.rows.iter().any(|r| r.person_id == "p999"));
    assert_eq!(page1.subject_rank, Some(587));
    let subj = page1
        .subject_row
        .as_ref()
        .ok_or("subject_row must be populated even past 500")?;
    assert_eq!(subj.person_id, "p587");
    assert_eq!(subj.rank, 587);

    // Jump-to-Me page using `subject_rank`: offset = ((587 - 1) / 50) * 50 = 550.
    let jump_offset = ((page1.subject_rank.unwrap_or(1) - 1) / 50) * 50;
    let jump_page = build_rankings_query(
        &RankingsQuery {
            offset: jump_offset,
            limit: 50,
            ..RankingsQuery::default()
        },
        Some(&sess),
        false,
        &db,
        None,
    );
    let found = jump_page
        .rows
        .iter()
        .find(|r| r.person_id == "p587")
        .ok_or("player must appear on Jump-to-Me page")?;
    assert_eq!(found.rank, 587);

    // Server-side `sort_by = "age", sort_dir = "asc"` puts youngest (p1, age 21) first,
    // while `sort_dir = "desc"` puts oldest (p620, age 640) first!
    let age_desc = build_rankings_query(
        &RankingsQuery {
            offset: 0,
            limit: 5,
            sort_by: Some("age"),
            sort_dir: Some("desc"),
            ..RankingsQuery::default()
        },
        Some(&sess),
        false,
        &db,
        None,
    );
    assert_eq!(age_desc.rows[0].person_id, "p620");
    assert_eq!(age_desc.sort_by.as_deref(), Some("age"));
    assert_eq!(age_desc.sort_dir.as_deref(), Some("desc"));
    Ok(())
}

#[test]
fn t082_rankings_emits_full_world_sect_hegemony_independent_of_page_slice() -> TestRes {
    let mut db = WorldDb::new();
    db.upsert_sect(
        sid(1),
        SectRecord {
            id: "s1".to_owned(),
            name: "Azure Cloud Sect".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            leader_id: Some("p1".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            prev_hegemony_rank: Some(2),
            regions: vec!["r1".to_owned(), "r2".to_owned(), "r3".to_owned()],
            ..SectRecord::default()
        },
    );
    db.upsert_sect(
        sid(2),
        SectRecord {
            id: "s2".to_owned(),
            name: "Iron Blade Hall".to_owned(),
            kind: Some("minor".to_owned()),
            status: Some("active".to_owned()),
            leader_id: Some("p2".to_owned()),
            prev_hegemony_rank: Some(1),
            ..SectRecord::default()
        },
    );
    db.upsert_sect(
        sid(3),
        SectRecord {
            id: "s3".to_owned(),
            name: "Ruined Pavilion".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("fallen".to_owned()),
            fell_year: Some(1150),
            ..SectRecord::default()
        },
    );
    db.provinces.insert(
        vid(1),
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Cloud Reach".to_owned(),
            seat_place: Some("l1".to_owned()),
            ..ProvinceRecord::default()
        },
    );
    db.places.insert(
        lid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Cloud Peak".to_owned(),
            holder: Some(json!("s1")),
            ..PlaceRecord::default()
        },
    );
    let _ = db.ledger.mint(
        &Holder::Sect(sid(1)),
        50_000.0,
        &MoneyCause::Custom("t082_s1".to_owned()),
    );
    let _ = db.ledger.mint(
        &Holder::Sect(sid(2)),
        1_200.0,
        &MoneyCause::Custom("t082_s2".to_owned()),
    );

    let (p1, r1) = make_cultivator(1, "Patriarch Cloud", 4, 900.0, Some("s1"), Some("l1"), 0);
    let (p2, mut r2) = make_cultivator(2, "Iron Master", 2, 180.0, Some("s2"), None, 0);
    r2.is_player = true;
    db.upsert_person(p1, r1);
    db.upsert_person(p2, r2);
    insert_rating(&mut db, "p1", 6000.0, 0.0, None, 20);
    insert_rating(&mut db, "p2", 2500.0, 0.0, None, 12);

    let mut wars_map = OrdMap::new();
    wars_map.insert(
        "wars".to_owned(),
        json!([{ "id": "w1", "a": "s1", "d": "s2", "status": "active" }]),
    );
    db.world.w_wars = Some(wars_map);

    let sess = SessionState {
        player_id: "p2".to_owned(),
        ..SessionState::default()
    };

    // Request only `limit: 1` row — `sect_hegemony` must STILL include BOTH active sects
    // (excluding fallen s3) with full counts, treasury, war count, leader name, and rank delta.
    let view = build_rankings_query(
        &RankingsQuery {
            offset: 0,
            limit: 1,
            ..RankingsQuery::default()
        },
        Some(&sess),
        false,
        &db,
        None,
    );
    assert_eq!(view.rows.len(), 1);
    let heg = view
        .sect_hegemony
        .as_ref()
        .ok_or("sect_hegemony must be populated")?;
    assert_eq!(heg.len(), 2);
    assert_eq!(heg[0].sect_id, "s1");
    assert_eq!(heg[0].rank, 1);
    assert_eq!(heg[0].prev_rank, Some(2));
    assert_eq!(heg[0].rank_delta, 1);
    assert_eq!(heg[0].treasury_lt, 50_000.0);
    assert_eq!(heg[0].active_wars, 1);
    assert_eq!(heg[0].champions, 1);
    assert_eq!(heg[0].leader_name.as_deref(), Some("Patriarch Cloud"));
    assert!(!heg[0].is_player_sect);

    assert_eq!(heg[1].sect_id, "s2");
    assert_eq!(heg[1].rank, 2);
    assert_eq!(heg[1].prev_rank, Some(1));
    assert_eq!(heg[1].rank_delta, -1);
    assert!(heg[1].is_player_sect);
    assert_eq!(heg[1].ranked_count, 1);
    Ok(())
}

#[test]
fn t082_wire_requests_and_dtos_roundtrip_and_accept_legacy_json() -> TestRes {
    // Legacy Rankings request omitting all T-082 optional fields deserializes cleanly.
    let legacy_req: ViewReq = serde_json::from_value(json!({
        "kind": "rankings",
        "realm_filter": null,
        "offset": 0,
        "limit": 50
    }))
    .map_err(|e| format!("legacy rankings req: {e}"))?;
    assert!(matches!(
        legacy_req,
        ViewReq::Rankings {
            query: None,
            sort_by: None,
            known_only: None,
            ..
        }
    ));

    // Legacy CharacterFinder request omitting sort_by/sort_dir/known_only deserializes cleanly.
    let legacy_cf: ViewReq = serde_json::from_value(json!({
        "kind": "character_finder",
        "query": "han",
        "realm_filter": null,
        "sect_filter": null,
        "alive_only": true,
        "offset": 0,
        "limit": 25
    }))
    .map_err(|e| format!("legacy finder req: {e}"))?;
    assert!(matches!(
        legacy_cf,
        ViewReq::CharacterFinder {
            sort_by: None,
            sort_dir: None,
            known_only: None,
            ..
        }
    ));

    // Legacy RankingsView omitting subject_rank / sect_hegemony deserializes cleanly.
    let legacy_view: RankingsView = serde_json::from_value(json!({
        "ratings_season": 4800,
        "realm_filter": null,
        "offset": 0,
        "limit": 50,
        "total": 0,
        "rows": []
    }))
    .map_err(|e| format!("legacy rankings view: {e}"))?;
    assert_eq!(legacy_view.subject_rank, None);
    assert_eq!(legacy_view.sect_hegemony, None);

    // SectHegemonyDto round-trips cleanly.
    let dto = SectHegemonyDto {
        sect_id: "s1".to_owned(),
        name: "Heavenly Axis".to_owned(),
        rank: 1,
        prev_rank: Some(2),
        rank_delta: 1,
        sect_kind: "great".to_owned(),
        tier: "Great".to_owned(),
        provinces: 8,
        places: 24,
        member_count: 140,
        ranked_count: 120,
        power_score: 9850.5,
        treasury_lt: 120_000.0,
        champions: 2,
        active_wars: 1,
        leader_id: Some("p1".to_owned()),
        leader_name: Some("Master Xuan".to_owned()),
        hq_place_id: Some("l1".to_owned()),
        is_player_sect: false,
    };
    let wire = serde_json::to_value(&dto).map_err(|e| format!("ser dto: {e}"))?;
    let back: SectHegemonyDto = serde_json::from_value(wire).map_err(|e| format!("de dto: {e}"))?;
    assert_eq!(back, dto);

    // Verify SimHost::post handles both updated ViewReqs end-to-end.
    let mut host = SimHost::new(42);
    let req_json = serde_json::to_string(&WireRequest::View {
        view: legacy_req,
        locale: Some("en".to_owned()),
    })
    .map_err(|e| format!("ser wire req: {e}"))?;
    let reply_bytes = host.post(req_json.as_bytes());
    let reply: Reply =
        serde_json::from_slice(&reply_bytes).map_err(|e| format!("de wire reply: {e}"))?;
    assert!(matches!(reply, Reply::Rankings(_)));
    Ok(())
}

#[test]
fn reg_w4r2_06_sect_hegemony_prev_rank_strips_99_and_no_current_rank_fallback() -> TestRes {
    let mut db = WorldDb::new();
    // s1: strong sect with `hegemony_rank: Some(2)` and NO `prev_hegemony_rank` -> must NOT fall
    // back to current `hegemony_rank` (prev_rank == None, rank_delta == 0).
    db.upsert_sect(
        sid(1),
        SectRecord {
            id: "s1".to_owned(),
            name: "First Peak Sect".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            hegemony_rank: Some(2),
            prev_hegemony_rank: None,
            regions: vec!["r1".to_owned(), "r2".to_owned()],
            ..SectRecord::default()
        },
    );
    // s2: hydrated sect whose `prev_hegemony_rank` is the legacy `#99` sentinel -> MUST strip
    // `>= 99` so `prev_rank == None` and `rank_delta == 0` (never `+97`!).
    db.upsert_sect(
        sid(2),
        SectRecord {
            id: "s2".to_owned(),
            name: "Sentinel Valley".to_owned(),
            kind: Some("major".to_owned()),
            status: Some("active".to_owned()),
            hegemony_rank: Some(99),
            prev_hegemony_rank: Some(99),
            ..SectRecord::default()
        },
    );
    // s3: hydrated sect with valid `extras["hegemony_rank_prev"] = 5` -> honored!
    let mut s3 = SectRecord {
        id: "s3".to_owned(),
        name: "Rising Lotus".to_owned(),
        kind: Some("minor".to_owned()),
        status: Some("active".to_owned()),
        prev_hegemony_rank: None,
        ..SectRecord::default()
    };
    s3.extras.insert("hegemony_rank_prev".to_owned(), json!(5));
    db.upsert_sect(sid(3), s3);

    let view = build_rankings_query(
        &RankingsQuery {
            offset: 0,
            limit: 10,
            ..RankingsQuery::default()
        },
        None,
        true,
        &db,
        None,
    );
    let heg = view
        .sect_hegemony
        .as_ref()
        .ok_or("sect_hegemony must be populated")?;
    assert_eq!(heg.len(), 3);

    let r1 = heg.iter().find(|r| r.sect_id == "s1").ok_or("s1 missing")?;
    assert_eq!(r1.rank, 1);
    assert_eq!(
        r1.prev_rank, None,
        "must not fall back to current hegemony_rank"
    );
    assert_eq!(r1.rank_delta, 0);

    let r2 = heg.iter().find(|r| r.sect_id == "s2").ok_or("s2 missing")?;
    assert_eq!(r2.prev_rank, None, "#99 sentinel must be stripped");
    assert_eq!(r2.rank_delta, 0);

    let r3 = heg.iter().find(|r| r.sect_id == "s3").ok_or("s3 missing")?;
    assert_eq!(r3.prev_rank, Some(5));
    assert_eq!(r3.rank_delta, 5 - r3.rank as i32);
    Ok(())
}

#[test]
fn t082_finder_numeric_tie_break_and_ascended_rating_masking() -> TestRes {
    let mut db = WorldDb::new();
    // Same realm/age/rating: numeric tie-breaker MUST place "p2" before "p10" (not lex "p10" < "p2").
    let (p10, r10) = make_cultivator(10, "Tie Cultivator", 2, 100.0, None, None, 0);
    let (p2, r2) = make_cultivator(2, "Tie Cultivator", 2, 100.0, None, None, 0);
    let (p3, mut r3) = make_cultivator(3, "Ascended Immortal", 4, 1400.0, None, None, 0);
    r3.extras.insert("ascended".to_owned(), json!(true));
    db.upsert_person(p10, r10);
    db.upsert_person(p2, r2);
    db.upsert_person(p3, r3);
    insert_rating(&mut db, "p10", 2000.0, 0.0, None, 10);
    insert_rating(&mut db, "p2", 2000.0, 0.0, None, 10);
    insert_rating(&mut db, "p3", 9999.0, 0.0, None, 50);

    let view = build_character_finder_for(
        &CharacterFinderQuery {
            alive_only: true,
            offset: 0,
            limit: 10,
            sort_by: Some("rating"),
            sort_dir: Some("desc"),
            ..CharacterFinderQuery::default()
        },
        &db,
        None,
        true,
        None,
    );
    let ids: Vec<&str> = view.rows.iter().map(|r| r.person_id.as_str()).collect();
    // Rated ties p2 before p10; ascended p3 has masked rating == None so sorts after rated rows.
    assert_eq!(ids, vec!["p2", "p10", "p3"]);
    assert_eq!(view.rows[2].rating, None);
    Ok(())
}

#[test]
fn t082_rankings_query_all_sort_keys_filters_and_explicit_subject_id() -> TestRes {
    let mut db = WorldDb::new();
    db.places.insert(
        lid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Azure Market".to_owned(),
            ..PlaceRecord::default()
        },
    );
    db.places.insert(
        lid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Hidden Grotto".to_owned(),
            hidden: Some(true),
            ..PlaceRecord::default()
        },
    );
    let (p1, mut r1) = make_cultivator(1, "Bạch Lam", 2, 80.0, Some("s1"), Some("l1"), 0);
    r1.is_player = true;
    r1.met_list = vec![json!("p2")];
    let (p2, r2) = make_cultivator(2, "Ánh Dương", 4, 420.0, None, Some("l1"), 0);
    let (p3, r3) = make_cultivator(3, "Cổ Hư", 3, 250.0, None, Some("l2"), 0);
    for (id, rec) in [(p1, r1), (p2, r2), (p3, r3)] {
        db.upsert_person(id, rec);
    }
    // p1: rating 2000, prev 1800 (+200 delta), 30 matches
    // p2: rating 4000, prev 3950 (+50 delta), 8 matches
    // p3: rating 3000, prev 2600 (+400 delta), 15 matches
    insert_rating(&mut db, "p1", 2000.0, 0.0, Some(1800.0), 30);
    insert_rating(&mut db, "p2", 4000.0, 0.0, Some(3950.0), 8);
    insert_rating(&mut db, "p3", 3000.0, 0.0, Some(2600.0), 15);

    let mut sess = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    sess.knowledge.insert("places".to_owned(), json!(["l1"]));

    // sort_by = matches (desc) -> p1 (30), p3 (15), p2 (8)
    let by_matches = build_rankings_query(
        &RankingsQuery {
            limit: 10,
            sort_by: Some("matches"),
            ..RankingsQuery::default()
        },
        Some(&sess),
        true,
        &db,
        None,
    );
    let m_ids: Vec<&str> = by_matches
        .rows
        .iter()
        .map(|r| r.person_id.as_str())
        .collect();
    assert_eq!(m_ids, vec!["p1", "p3", "p2"]);

    // sort_by = name (default asc, diacritic-folded) -> Ánh (p2), Bạch (p1), Cổ (p3)
    let by_name = build_rankings_query(
        &RankingsQuery {
            limit: 10,
            sort_by: Some("name"),
            ..RankingsQuery::default()
        },
        Some(&sess),
        true,
        &db,
        None,
    );
    let n_ids: Vec<&str> = by_name.rows.iter().map(|r| r.person_id.as_str()).collect();
    assert_eq!(n_ids, vec!["p2", "p1", "p3"]);

    // sort_by = realm (desc) -> p2 (4), p3 (3), p1 (2)
    let by_realm = build_rankings_query(
        &RankingsQuery {
            limit: 10,
            sort_by: Some("realm"),
            ..RankingsQuery::default()
        },
        Some(&sess),
        true,
        &db,
        None,
    );
    let r_ids: Vec<&str> = by_realm.rows.iter().map(|r| r.person_id.as_str()).collect();
    assert_eq!(r_ids, vec!["p2", "p3", "p1"]);

    // sort_by = delta (desc) -> p3 (+400), p1 (+200), p2 (+50)
    let by_delta = build_rankings_query(
        &RankingsQuery {
            limit: 10,
            sort_by: Some("delta"),
            ..RankingsQuery::default()
        },
        Some(&sess),
        true,
        &db,
        None,
    );
    let d_ids: Vec<&str> = by_delta.rows.iter().map(|r| r.person_id.as_str()).collect();
    assert_eq!(d_ids, vec!["p3", "p1", "p2"]);

    // mortal known_only excludes unknown p3; location_filter + query + explicit subject_id work.
    let mortal_known = build_rankings_query(
        &RankingsQuery {
            limit: 10,
            known_only: true,
            location_filter: Some("l1"),
            query: Some("anh"),
            subject_id: Some("p2"),
            ..RankingsQuery::default()
        },
        Some(&sess),
        false,
        &db,
        None,
    );
    assert_eq!(mortal_known.total, 1);
    assert_eq!(mortal_known.rows[0].person_id, "p2");
    assert_eq!(mortal_known.subject_rank, Some(1));
    Ok(())
}
