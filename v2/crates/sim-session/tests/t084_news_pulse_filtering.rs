//! Wave 4A `T-084` integration tests: non-personal News & Pulse `ev.news == true` significance
//! filtering, reverse-scan Pulse, priority-ranked `run_s10_news`, single-RPC `category_counts`,
//! real `"world"` / `"major"` / `"watched"` filters, server-side search, and World Legends `#99`
//! sentinel removal.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{NewsView, Reply, ViewReq, WireRequest};
use sim_core::{EventId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{EventRecord, FsAssetSource, GameData, PersonRecord, PlaceRecord, SectRecord};
use sim_session::SimHost;
use sim_session::views::observer_god::{
    ObserverDashboardParams, build_observer_dashboard_with_gd, build_world_legends_for,
};
use sim_session::views::story::{NewsFeedQuery, build_news_feed_query};
use sim_state::WorldDb;
use sim_story::agency::dao_lineages::{KIND_BLOOD, RegisterLineageReq, register_lineage};

type TestRes = Result<(), String>;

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

fn push_ev(db: &mut WorldDb, n: u32, mut ev: EventRecord) {
    let Some(id) = EventId::from_u32(n) else {
        return;
    };
    ev.id = id.to_string();
    db.upsert_event(id, ev);
}

#[test]
fn t084_news_filters_non_personal_significance_and_computes_single_rpc_category_counts() -> TestRes
{
    let mut db = WorldDb::new();

    // 1. Mundane non-news noise (MUST be excluded from NewsView & counts).
    push_ev(
        &mut db,
        1,
        EventRecord {
            year: 1200,
            season: 0,
            event_type: Some("tick_death".to_owned()),
            kind: Some("tick_death".to_owned()),
            news: Some(false),
            text: "An unnamed Qi Refining disciple passed away quietly.".to_owned(),
            ..EventRecord::default()
        },
    );
    // 2. Off-screen NPC event with `newsworthy: false` (MUST NOT leak into `personal` or `all`!).
    push_ev(
        &mut db,
        2,
        EventRecord {
            year: 1200,
            season: 0,
            event_type: Some("story".to_owned()),
            kind: Some("ev_npc_training_rivalry".to_owned()),
            text: "Two distant strangers sparred in training.".to_owned(),
            people: vec![json!("p88"), json!("p89")],
            data: Some(json!({ "npc_event": true, "newsworthy": false, "news": false })),
            ..EventRecord::default()
        },
    );
    // 3. Hidden secret chronicle (MUST NEVER leak).
    push_ev(
        &mut db,
        3,
        EventRecord {
            year: 1200,
            season: 0,
            event_type: Some("hidden".to_owned()),
            news: Some(true),
            text: "Unrevealed forbidden conspiracy.".to_owned(),
            data: Some(json!({ "secret": true })),
            ..EventRecord::default()
        },
    );
    // 4. Personal player event (`news: None` — personal bypasses `ev.news == true` gate!).
    push_ev(
        &mut db,
        4,
        EventRecord {
            year: 1200,
            season: 1,
            event_type: Some("story".to_owned()),
            kind: Some("st_player_qi".to_owned()),
            people: vec![json!("p1")],
            text: "You meditated beneath the spirit waterfall.".to_owned(),
            ..EventRecord::default()
        },
    );
    // 5. Real world event (`news: Some(true)`, Tier 4 Macro).
    push_ev(
        &mut db,
        5,
        EventRecord {
            year: 1200,
            season: 1,
            event_type: Some("era_shift".to_owned()),
            kind: Some("era_shift".to_owned()),
            news: Some(true),
            text: "The Age of Rising Tides dawned across the continent.".to_owned(),
            ..EventRecord::default()
        },
    );
    // 6. Sect war event (`news: Some(true)`, Tier 4 Macro, watched sect s7).
    push_ev(
        &mut db,
        6,
        EventRecord {
            year: 1200,
            season: 2,
            event_type: Some("sect_war_started".to_owned()),
            kind: Some("sect_war_started".to_owned()),
            news: Some(true),
            people: vec![json!("s7"), json!("s8")],
            text: "Azure Cloud Sect declared war on Iron Blade Hall.".to_owned(),
            ..EventRecord::default()
        },
    );
    // 7. Cast breakthrough (`news: Some(true)`, Tier 2 Notable Cast, watched person p42).
    push_ev(
        &mut db,
        7,
        EventRecord {
            year: 1200,
            season: 2,
            event_type: Some("breakthrough".to_owned()),
            kind: Some("breakthrough".to_owned()),
            news: Some(true),
            people: vec![json!("p42")],
            text: "Lin Qing reached Golden Core.".to_owned(),
            data: Some(json!({ "realm_index": 2 })),
            ..EventRecord::default()
        },
    );
    // 8. Uncovered chronicle (`uncovered: true`).
    push_ev(
        &mut db,
        8,
        EventRecord {
            year: 1200,
            season: 3,
            event_type: Some("chronicle".to_owned()),
            kind: Some("relic_claimed".to_owned()),
            news: Some(true),
            text: "The Jade Seal chronicle was uncovered at Crane Ridge.".to_owned(),
            data: Some(json!({ "uncovered": true, "chronicle": true })),
            ..EventRecord::default()
        },
    );
    // 9. Divine decree (`news: Some(true)`, Tier 3).
    push_ev(
        &mut db,
        9,
        EventRecord {
            year: 1200,
            season: 3,
            event_type: Some("divine_intervention".to_owned()),
            kind: Some("divine_blessing".to_owned()),
            news: Some(true),
            text: "Heavenly Providence blessed the northern plains.".to_owned(),
            data: Some(json!({ "divine": true })),
            ..EventRecord::default()
        },
    );

    let mut watched = OrdMap::new();
    watched.insert("s7".to_owned(), "sect".to_owned());
    watched.insert("p42".to_owned(), "person".to_owned());

    // Single RPC fetches page + ALL category_counts simultaneously!
    let all_view = build_news_feed_query(
        &NewsFeedQuery {
            category: None,
            offset: 0,
            limit: 3,
            locale: "en",
            player_id: Some("p1"),
            watched_targets: Some(&watched),
            ..NewsFeedQuery::default()
        },
        &db,
        None,
    );
    assert_eq!(all_view.total, 6);
    assert_eq!(all_view.rows.len(), 3);
    // Reverse chronological order: e9, e8, e7 on page 1.
    assert_eq!(all_view.rows[0].id, "e9");
    assert_eq!(all_view.rows[1].id, "e8");
    assert_eq!(all_view.rows[2].id, "e7");

    let counts = all_view
        .category_counts
        .as_ref()
        .ok_or("category_counts must be populated")?;
    assert_eq!(counts.get("all"), Some(&6));
    assert_eq!(counts.get("personal"), Some(&1));
    assert_eq!(counts.get("sects"), Some(&1));
    assert_eq!(counts.get("cast"), Some(&1));
    assert_eq!(counts.get("chronicles"), Some(&1));
    assert_eq!(counts.get("divine"), Some(&1));
    assert_eq!(counts.get("world"), Some(&2)); // e5 era_shift + e8 relic_claimed
    assert_eq!(counts.get("major"), Some(&4)); // e5(T4), e6(T4), e8(T3 relic_claimed), e9(T3 divine)
    assert_eq!(counts.get("watched"), Some(&2)); // e6(s7), e7(p42)

    // Verify each individual filter matches `category_counts` 1:1.
    for (cat, expected) in [
        ("world", 2_u32),
        ("sects", 1),
        ("cast", 1),
        ("personal", 1),
        ("chronicles", 1),
        ("divine", 1),
        ("major", 4),
        ("watched", 2),
    ] {
        let sub = build_news_feed_query(
            &NewsFeedQuery {
                category: Some(cat),
                offset: 0,
                limit: 50,
                locale: "en",
                player_id: Some("p1"),
                watched_targets: Some(&watched),
                ..NewsFeedQuery::default()
            },
            &db,
            None,
        );
        assert_eq!(sub.total, expected, "filter '{cat}' total mismatch");
    }

    // Intersecting `major_only` + `watched_only` narrows cleanly to e6 (s7 war, Tier 4).
    let major_watched = build_news_feed_query(
        &NewsFeedQuery {
            category: None,
            offset: 0,
            limit: 50,
            locale: "en",
            player_id: Some("p1"),
            major_only: true,
            watched_only: true,
            watched_targets: Some(&watched),
            ..NewsFeedQuery::default()
        },
        &db,
        None,
    );
    assert_eq!(major_watched.total, 1);
    assert_eq!(major_watched.rows[0].id, "e6");

    // Server-side `query` search finds e5 ("Rising Tides") even with `limit: 1`.
    let search_view = build_news_feed_query(
        &NewsFeedQuery {
            offset: 0,
            limit: 1,
            locale: "en",
            player_id: Some("p1"),
            query: Some("rising tides"),
            ..NewsFeedQuery::default()
        },
        &db,
        None,
    );
    assert_eq!(search_view.total, 1);
    assert_eq!(search_view.rows[0].id, "e5");
    Ok(())
}

#[test]
fn t084_observer_pulse_reverse_scans_and_excludes_non_news_noise() -> TestRes {
    let mut db = WorldDb::new();
    let l1 = PlaceId::from_u32(1).ok_or("l1")?;
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Crane Peak".to_owned(),
            ..PlaceRecord::default()
        },
    );

    // 15 genuine `news: Some(true)` events (e1..e15).
    for n in 1..=15_u32 {
        push_ev(
            &mut db,
            n,
            EventRecord {
                year: 1200 + i64::from(n),
                season: (i64::from(n)) % 4,
                event_type: Some("breakthrough".to_owned()),
                kind: Some("breakthrough".to_owned()),
                news: Some(true),
                text: format!("Significant headline #{n}"),
                places: vec![json!("l1")],
                ..EventRecord::default()
            },
        );
    }
    // Append 100 mundane `news: Some(false)` events + 1 hidden chronicle AFTER e15.
    for n in 16..=115_u32 {
        push_ev(
            &mut db,
            n,
            EventRecord {
                year: 1220,
                season: 0,
                event_type: Some("coloc_duel".to_owned()),
                news: Some(false),
                text: format!("Mundane spar noise #{n}"),
                ..EventRecord::default()
            },
        );
    }
    push_ev(
        &mut db,
        116,
        EventRecord {
            year: 1220,
            season: 1,
            event_type: Some("hidden".to_owned()),
            news: Some(true),
            text: "Hidden secret".to_owned(),
            data: Some(json!({ "secret": true })),
            ..EventRecord::default()
        },
    );

    let watched = OrdMap::new();
    let dash = build_observer_dashboard_with_gd(
        &ObserverDashboardParams {
            year: 1220,
            season: 2,
            observer_mode: true,
            sandbox_enabled: false,
            storyteller_preset: "standard",
            locale: "en",
            watched_targets: &watched,
            pinned_replays: &[],
            db: &db,
        },
        None,
        None,
    );

    let entries = dash
        .recent_pulse_entries
        .as_ref()
        .ok_or("recent_pulse_entries missing")?;
    assert_eq!(entries.len(), 12);
    assert_eq!(dash.recent_headlines.len(), 12);
    // Newest 12 significant headlines: #15 down to #4 — zero noise, zero hidden!
    assert_eq!(entries[0].headline, "Significant headline #15");
    assert_eq!(entries[11].headline, "Significant headline #4");
    assert!(entries.iter().all(|e| !e.headline.contains("Mundane")));
    assert!(entries.iter().all(|e| !e.headline.contains("Hidden")));
    Ok(())
}

#[test]
fn t084_news_feed_wire_dispatch_and_legacy_serde_compat() -> TestRes {
    let mut host = SimHost::new(99);
    // Verify `SimHost::post` wires `ViewReq::NewsFeed` with `query`, `major_only`, `watched_only`,
    // and `category_counts` end-to-end.
    let req_json = serde_json::to_string(&WireRequest::View {
        view: ViewReq::NewsFeed {
            category: Some("major".to_owned()),
            offset: 0,
            limit: 10,
            query: None,
            major_only: Some(true),
            watched_only: Some(false),
        },
        locale: Some("en".to_owned()),
    })
    .map_err(|e| format!("ser news req: {e}"))?;
    let reply_bytes = host.post(req_json.as_bytes());
    let reply: Reply =
        serde_json::from_slice(&reply_bytes).map_err(|e| format!("de news reply: {e}"))?;
    match reply {
        Reply::NewsFeed(nv) => {
            assert!(
                nv.category_counts.is_some(),
                "dispatched NewsFeed must include category_counts"
            );
        }
        other => return Err(format!("expected NewsFeed reply, got {other:?}")),
    }

    // Legacy NewsView & ViewReq::NewsFeed JSON without T-084 optional fields deserialize cleanly.
    let legacy_req: ViewReq = serde_json::from_value(json!({
        "kind": "news_feed",
        "category": null,
        "offset": 0,
        "limit": 20
    }))
    .map_err(|e| format!("legacy news req: {e}"))?;
    assert!(matches!(
        legacy_req,
        ViewReq::NewsFeed {
            query: None,
            major_only: None,
            watched_only: None,
            ..
        }
    ));
    let legacy_view: NewsView = serde_json::from_value(json!({
        "category": null,
        "offset": 0,
        "limit": 20,
        "total": 0,
        "rows": []
    }))
    .map_err(|e| format!("legacy news view: {e}"))?;
    assert_eq!(legacy_view.category_counts, None);
    Ok(())
}

#[test]
fn t084_world_legends_never_emits_99_sentinel_for_unranked_great_powers() -> TestRes {
    let mut db = WorldDb::new();
    let s1 = SectId::from_u32(1).ok_or("s1")?;
    let s2 = SectId::from_u32(2).ok_or("s2")?;
    let s3 = SectId::from_u32(3).ok_or("s3")?;
    db.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "First Heaven Sect".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            hegemony_rank: Some(1),
            ..SectRecord::default()
        },
    );
    db.upsert_sect(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            name: "Unranked Rising Great Sect".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            hegemony_rank: None,
            ..SectRecord::default()
        },
    );
    db.upsert_sect(
        s3,
        SectRecord {
            id: "s3".to_owned(),
            name: "Fallen Ancient Great Sect".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("fallen".to_owned()),
            fell_year: Some(900),
            hegemony_rank: None,
            ..SectRecord::default()
        },
    );

    let wl = build_world_legends_for(1200, "en", &db, None, true);
    assert_eq!(wl.great_powers.len(), 3);
    for gp in &wl.great_powers {
        assert_ne!(
            gp.hegemony_rank, 99,
            "WorldLegends great_powers must never emit #99 sentinel (got 99 for {})",
            gp.sect_id
        );
    }
    Ok(())
}

#[test]
fn reg_w4r2_01_live_validator_npc_event_respects_significance_and_category() -> TestRes {
    let mut db = WorldDb::new();
    // Live `validator.rs` shape: `event_type = "npc_event"`, `kind = "ev_*"`, NO `data["npc_event"]`.
    // 1. Non-newsworthy off-screen NPC event -> MUST be excluded (never misclassified as `"story"`).
    push_ev(
        &mut db,
        1,
        EventRecord {
            year: 1200,
            season: 0,
            event_type: Some("npc_event".to_owned()),
            kind: Some("ev_npc_idle_chat".to_owned()),
            news: Some(false),
            people: vec![json!("p88")],
            text: "A distant NPC chatted by the tea stall.".to_owned(),
            ..EventRecord::default()
        },
    );
    // 2. Newsworthy off-screen NPC event -> MUST be included under `"npc_event"` (not `"story"` or raw `"ev_*"`).
    push_ev(
        &mut db,
        2,
        EventRecord {
            year: 1200,
            season: 1,
            event_type: Some("npc_event".to_owned()),
            kind: Some("ev_npc_secret_legacy".to_owned()),
            news: Some(true),
            people: vec![json!("p88")],
            text: "A wandering genius unearthed an ancient sword manual.".to_owned(),
            ..EventRecord::default()
        },
    );
    // 3. Player-involving `npc_event` with `news: false` -> personal bypass MUST keep it!
    push_ev(
        &mut db,
        3,
        EventRecord {
            year: 1200,
            season: 2,
            event_type: Some("npc_event".to_owned()),
            kind: Some("ev_npc_visits_player".to_owned()),
            news: Some(false),
            people: vec![json!("p1"), json!("p88")],
            text: "An old friend visited your cave abode.".to_owned(),
            ..EventRecord::default()
        },
    );
    // 4. Non-NPC `ev_` story event (`event_type: None`) -> MUST preserve `"story"` category (`rc19_5c_03`).
    push_ev(
        &mut db,
        4,
        EventRecord {
            year: 1200,
            season: 3,
            event_type: None,
            kind: Some("ev_player_omen".to_owned()),
            news: Some(true),
            text: "A crimson crane circled overhead.".to_owned(),
            ..EventRecord::default()
        },
    );

    let view = build_news_feed_query(
        &NewsFeedQuery {
            limit: 20,
            locale: "en",
            player_id: Some("p1"),
            ..NewsFeedQuery::default()
        },
        &db,
        None,
    );
    assert_eq!(view.total, 3);
    assert!(!view.rows.iter().any(|r| r.id == "e1"));
    let r2 = view
        .rows
        .iter()
        .find(|r| r.id == "e2")
        .ok_or("e2 missing")?;
    assert_eq!(r2.category, "npc_event");
    let r3 = view
        .rows
        .iter()
        .find(|r| r.id == "e3")
        .ok_or("e3 missing")?;
    assert_eq!(r3.category, "npc_event");
    let r4 = view
        .rows
        .iter()
        .find(|r| r.id == "e4")
        .ok_or("e4 missing")?;
    assert_eq!(r4.category, "story");

    let counts = view.category_counts.as_ref().ok_or("counts missing")?;
    assert_eq!(counts.get("all"), Some(&3));
    assert_eq!(counts.get("personal"), Some(&2)); // e3 (involves p1) + e4 ("story")
    assert_eq!(counts.get("cast"), Some(&2)); // e2 + e3 (`npc_event`)
    Ok(())
}

#[test]
fn reg_w4r2_02_event_might_have_text_accepts_all_l10n_sources() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::new();
    let s1 = SectId::from_u32(1).ok_or("s1")?;
    let s2 = SectId::from_u32(2).ok_or("s2")?;
    db.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Azure Cloud Sect".to_owned(),
            ..SectRecord::default()
        },
    );
    db.upsert_sect(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            name: "Crimson Lotus Hall".to_owned(),
            ..SectRecord::default()
        },
    );

    // 1. `text_params` only (empty `ev.text`, `text_key: None`).
    let mut tp = OrdMap::new();
    tp.insert("en".to_owned(), json!("Text params EN headline."));
    tp.insert("vi".to_owned(), json!("Tiêu đề từ text_params."));
    push_ev(
        &mut db,
        1,
        EventRecord {
            year: 1200,
            season: 0,
            event_type: Some("era_shift".to_owned()),
            news: Some(true),
            text: String::new(),
            text_params: Some(tp),
            ..EventRecord::default()
        },
    );
    // 2. `sect_treaty_signed` with empty `ev.text` and no `text_key`/`prose`.
    push_ev(
        &mut db,
        2,
        EventRecord {
            year: 1200,
            season: 1,
            event_type: Some("sect_treaty_signed".to_owned()),
            news: Some(true),
            text: String::new(),
            data: Some(json!({ "sects": ["s1", "s2"], "treaty_kind": "pact" })),
            ..EventRecord::default()
        },
    );
    // 3. `data["text_zh_CN"]` only.
    push_ev(
        &mut db,
        3,
        EventRecord {
            year: 1200,
            season: 2,
            event_type: Some("grand_auction".to_owned()),
            news: Some(true),
            text: String::new(),
            data: Some(json!({ "text_zh_CN": "万宝拍卖大典正式开启。" })),
            ..EventRecord::default()
        },
    );
    // 4. `data["l10n_id"]` resolved through real `GameData` Tier-2 overlay (`events_hooks`).
    push_ev(
        &mut db,
        4,
        EventRecord {
            year: 1200,
            season: 3,
            event_type: Some("relic_claimed".to_owned()),
            news: Some(true),
            text: String::new(),
            data: Some(json!({
                "l10n_domain": "events_hooks",
                "l10n_id": "ev_trait_ancient_text",
                "l10n_subs": { "root": "Lin Qing", "place": "Azure Peak" }
            })),
            ..EventRecord::default()
        },
    );

    let view_en = build_news_feed_query(
        &NewsFeedQuery {
            limit: 20,
            locale: "en",
            ..NewsFeedQuery::default()
        },
        &db,
        Some(&gd),
    );
    let en_ids: Vec<&str> = view_en.rows.iter().map(|r| r.id.as_str()).collect();
    assert!(
        en_ids.contains(&"e1"),
        "text_params event dropped: {en_ids:?}"
    );
    assert!(
        en_ids.contains(&"e2"),
        "sect_treaty_signed event dropped: {en_ids:?}"
    );
    assert!(en_ids.contains(&"e4"), "l10n_id event dropped: {en_ids:?}");
    let r4 = view_en.rows.iter().find(|r| r.id == "e4").ok_or("e4")?;
    assert!(
        r4.text_markup.contains("Lin Qing") && r4.text_markup.contains("Azure Peak"),
        "l10n_id overlay failed to substitute: {}",
        r4.text_markup
    );

    let view_zh = build_news_feed_query(
        &NewsFeedQuery {
            limit: 20,
            locale: "zh_CN",
            ..NewsFeedQuery::default()
        },
        &db,
        Some(&gd),
    );
    let r3 = view_zh
        .rows
        .iter()
        .find(|r| r.id == "e3")
        .ok_or("text_zh_CN event dropped")?;
    assert!(r3.text_markup.contains("万宝拍卖大典"));
    Ok(())
}

#[test]
fn reg_w4r2_03_string_data_news_v1_tiers_and_lineage_founded() -> TestRes {
    let mut db = WorldDb::new();
    let founder = PersonId::from_u32(10).ok_or("p10")?;
    db.upsert_person(
        founder,
        PersonRecord {
            id: "p10".to_owned(),
            name: "Lý Thanh Phong".to_owned(),
            alive: true,
            realm_index: 3,
            ..PersonRecord::default()
        },
    );

    // 1. Live `register_lineage(..., emit_event: true)` MUST emit `news: Some(true)` & Tier 3!
    let created = register_lineage(
        &mut db,
        &RegisterLineageReq {
            founder_id: founder,
            kind: KIND_BLOOD,
            lineage_name: "",
            founded_year: 1205,
            sect_id: "",
            initial_points: 50.0,
            emit_event: true,
            season: 1,
        },
    );
    assert!(created.is_some(), "register_lineage must succeed");
    let (_, lin_ev) = db
        .events
        .iter()
        .find(|(_, e)| e.event_type.as_deref() == Some("lineage_founded"))
        .ok_or("lineage_founded event not emitted")?;
    assert_eq!(
        lin_ev.news,
        Some(true),
        "lineage_founded must set news: Some(true)"
    );
    let lin_id = lin_ev.id.clone();

    // 2. String `data["news"]` non-empty -> passes; empty `""` -> excluded.
    push_ev(
        &mut db,
        50,
        EventRecord {
            year: 1205,
            season: 1,
            event_type: Some("betrayal".to_owned()),
            text: "A shocking betrayal shook the elders.".to_owned(),
            data: Some(json!({ "news": "betrayal" })),
            ..EventRecord::default()
        },
    );
    push_ev(
        &mut db,
        51,
        EventRecord {
            year: 1205,
            season: 1,
            event_type: Some("tie_end".to_owned()),
            text: "Empty string news sentinel must stay excluded.".to_owned(),
            data: Some(json!({ "news": "" })),
            ..EventRecord::default()
        },
    );
    // 3. Expanded v1 MACRO_TYPES (`war_start`, `grand_auction`) pass even with `news: None` (Tier 4).
    push_ev(
        &mut db,
        52,
        EventRecord {
            year: 1205,
            season: 2,
            event_type: Some("war_start".to_owned()),
            text: "War erupted across the southern border.".to_owned(),
            ..EventRecord::default()
        },
    );
    push_ev(
        &mut db,
        53,
        EventRecord {
            year: 1205,
            season: 2,
            event_type: Some("grand_auction".to_owned()),
            text: "The once-in-a-century Grand Auction opened.".to_owned(),
            ..EventRecord::default()
        },
    );
    // 4. Expanded v1 MAJOR_TYPES (`arc_climax`, `artifact_forged`) with `news: Some(true)` -> Tier 3.
    push_ev(
        &mut db,
        54,
        EventRecord {
            year: 1205,
            season: 2,
            event_type: Some("artifact_forged".to_owned()),
            news: Some(true),
            text: "A Heaven-grade saber was forged.".to_owned(),
            ..EventRecord::default()
        },
    );
    // 5. `T084-NIT-1`: decree token in `event_type` passes `is_significant_news` without `data["divine"]`.
    push_ev(
        &mut db,
        55,
        EventRecord {
            year: 1205,
            season: 3,
            event_type: Some("heavenly_decree".to_owned()),
            text: "A heavenly decree echoed across the nine provinces.".to_owned(),
            ..EventRecord::default()
        },
    );

    let view = build_news_feed_query(
        &NewsFeedQuery {
            limit: 50,
            locale: "en",
            ..NewsFeedQuery::default()
        },
        &db,
        None,
    );
    let ids: Vec<&str> = view.rows.iter().map(|r| r.id.as_str()).collect();
    assert!(ids.contains(&lin_id.as_str()), "lineage_founded missing");
    assert!(ids.contains(&"e50"), "string data.news='betrayal' dropped");
    assert!(!ids.contains(&"e51"), "empty string data.news='' leaked");
    assert!(ids.contains(&"e52"), "v1 MACRO war_start dropped");
    assert!(ids.contains(&"e53"), "v1 MACRO grand_auction dropped");
    assert!(ids.contains(&"e54"), "v1 MAJOR artifact_forged dropped");
    assert!(ids.contains(&"e55"), "heavenly_decree dropped");

    let meta = view.row_meta.as_ref().ok_or("row_meta missing")?;
    assert_eq!(meta.get(&lin_id).and_then(|m| m.importance_tier), Some(3));
    assert_eq!(meta.get("e52").and_then(|m| m.importance_tier), Some(4));
    assert_eq!(meta.get("e53").and_then(|m| m.importance_tier), Some(4));
    assert_eq!(meta.get("e54").and_then(|m| m.importance_tier), Some(3));
    assert_eq!(meta.get("e55").and_then(|m| m.importance_tier), Some(3));
    Ok(())
}

#[test]
fn reg_w4r2_04_classify_event_flags_checks_event_type_and_clean_eras() -> TestRes {
    let mut db = WorldDb::new();
    // 1. `event_type = "sect_war_started"` with opaque `kind = "major_clash"` -> must match `sects`!
    push_ev(
        &mut db,
        1,
        EventRecord {
            year: 1200,
            season: 0,
            event_type: Some("sect_war_started".to_owned()),
            kind: Some("major_clash".to_owned()),
            news: Some(true),
            text: "Two major sects clashed at the pass.".to_owned(),
            ..EventRecord::default()
        },
    );
    // 2. Fallback untyped world event (`event_type: None, kind: None`) -> `world` YES, `eras` NO!
    push_ev(
        &mut db,
        2,
        EventRecord {
            year: 1200,
            season: 1,
            event_type: None,
            kind: None,
            news: Some(true),
            text: "A mysterious comet crossed the sky.".to_owned(),
            ..EventRecord::default()
        },
    );
    // 3. `scripted_world_event` -> BOTH `eras` AND `world` YES!
    push_ev(
        &mut db,
        3,
        EventRecord {
            year: 1200,
            season: 2,
            event_type: Some("scripted_world_event".to_owned()),
            news: Some(true),
            text: "The Spirit Vein Tide surged across the realm.".to_owned(),
            ..EventRecord::default()
        },
    );

    let view = build_news_feed_query(
        &NewsFeedQuery {
            limit: 20,
            locale: "en",
            ..NewsFeedQuery::default()
        },
        &db,
        None,
    );
    let counts = view.category_counts.as_ref().ok_or("counts missing")?;
    assert_eq!(
        counts.get("sects"),
        Some(&1),
        "e1 must match sects via event_type"
    );
    assert_eq!(
        counts.get("eras"),
        Some(&1),
        "only e3 (scripted_world_event), not fallback e2"
    );
    assert_eq!(
        counts.get("world"),
        Some(&2),
        "e2 fallback + e3 scripted_world_event"
    );

    let sects_only = build_news_feed_query(
        &NewsFeedQuery {
            category: Some("sects"),
            limit: 20,
            locale: "en",
            ..NewsFeedQuery::default()
        },
        &db,
        None,
    );
    assert_eq!(sects_only.total, 1);
    assert_eq!(sects_only.rows[0].id, "e1");
    Ok(())
}

#[test]
fn reg_w4r2_05_unread_ids_respects_last_seen_across_category_and_major_filters() -> TestRes {
    let mut db = WorldDb::new();
    // e1: older Tier-4 sect war; e2: middle Tier-2 cast breakthrough (watermark!); e3: newest Tier-4 sect war.
    push_ev(
        &mut db,
        1,
        EventRecord {
            year: 1200,
            season: 0,
            event_type: Some("sect_war_started".to_owned()),
            news: Some(true),
            text: "Older sect war (already seen).".to_owned(),
            ..EventRecord::default()
        },
    );
    push_ev(
        &mut db,
        2,
        EventRecord {
            year: 1200,
            season: 1,
            event_type: Some("breakthrough".to_owned()),
            news: Some(true),
            text: "Watermark cast breakthrough.".to_owned(),
            data: Some(json!({ "realm_index": 2 })),
            ..EventRecord::default()
        },
    );
    push_ev(
        &mut db,
        3,
        EventRecord {
            year: 1200,
            season: 2,
            event_type: Some("sect_war_ended".to_owned()),
            news: Some(true),
            text: "Newest sect war (unread).".to_owned(),
            ..EventRecord::default()
        },
    );

    let mut meta = OrdMap::new();
    meta.insert("last_seen_news_id".to_owned(), json!("e2"));
    db.world.w_meta = Some(meta);

    // Filtered by `category: Some("sects")` (which skips `e2`!) -> only `e3` may be unread!
    let sects_view = build_news_feed_query(
        &NewsFeedQuery {
            category: Some("sects"),
            limit: 20,
            locale: "en",
            ..NewsFeedQuery::default()
        },
        &db,
        None,
    );
    assert_eq!(sects_view.total, 2);
    assert_eq!(sects_view.unread_ids, Some(vec!["e3".to_owned()]));

    // Filtered by `major_only: true` (which also skips Tier-2 `e2`!) -> only `e3` may be unread!
    let major_view = build_news_feed_query(
        &NewsFeedQuery {
            major_only: true,
            limit: 20,
            locale: "en",
            ..NewsFeedQuery::default()
        },
        &db,
        None,
    );
    assert_eq!(major_view.total, 2);
    assert_eq!(major_view.unread_ids, Some(vec!["e3".to_owned()]));
    Ok(())
}
