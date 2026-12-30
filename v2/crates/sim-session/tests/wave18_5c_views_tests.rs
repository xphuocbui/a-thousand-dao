//! Wave 18 Sub-Lane `5C-views` regression tests (`RC18-5C-01..12`, `IC-W18-M1-04`,
//! `IC-W18-M2-01/03/04`, `IC-W18-M3-02..07`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{Command, PendingModalPayload, Reply, SettingsView, ViewReq, WireRequest};
use sim_core::{EventId, ItemId, OrdMap, PersonId, PlaceId, ProvinceId};
use sim_data::{
    DataVal, FsAssetSource, GameData, ItemRecord, PlaceRecord, ProvinceRecord, QuestRecord,
};
use sim_session::SimHost;
use sim_session::views::character::{
    InventoryQuery, build_character_detail, build_inventory_with_graphs,
};
use sim_session::views::craft_abode::{
    build_abode_detail_with_data, build_refining_detail_with_graphs,
};
use sim_session::views::fight::fight_compile::CompileGraphs;
use sim_session::views::lifecycle::{
    TitleStateParams, build_pending_modal_with_locale, build_title_state_localized,
    build_tribulation_detail_localized,
};
use sim_session::views::observer_god::{
    CharacterFinderQuery, ObserverDashboardParams, build_character_finder_for,
    build_observer_dashboard_with_gd, build_world_legends_for,
};
use sim_session::views::story::{
    build_news_feed_for_data, build_quests_state_for_locale, localized_event_text_with_gd,
};
use sim_session::views::tooltips::build_tooltip_detail_for;
use sim_session::views::world::{
    build_market_detail_for_locale, build_rankings_with_data, build_sect_detail_with_data,
};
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

fn load_y200_host(gd: Arc<GameData>) -> Result<SimHost, String> {
    let json = String::from_utf8(Y200.to_vec()).map_err(|e| format!("utf8: {e}"))?;
    let mut host = SimHost::new(20_261_227);
    host.attach_game_data(gd);
    let req = serde_json::to_vec(&WireRequest::Command {
        command: Command::ImportGodotJson { json },
        locale: Some("en".to_owned()),
    })
    .map_err(|e| format!("encode import: {e}"))?;
    let reply: Reply =
        serde_json::from_slice(&host.post(&req)).map_err(|e| format!("decode import: {e}"))?;
    if !matches!(reply, Reply::WorldSummary(_)) {
        return Err(format!("import failed: {reply:?}"));
    }
    Ok(host)
}

fn post_cmd(host: &mut SimHost, command: Command, locale: &str) -> Result<Reply, String> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some(locale.to_owned()),
    })
    .map_err(|e| format!("encode cmd: {e}"))?;
    serde_json::from_slice(&host.post(&req)).map_err(|e| format!("decode cmd: {e}"))
}

fn post_view(host: &mut SimHost, view: ViewReq, locale: &str) -> Result<Reply, String> {
    let req = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some(locale.to_owned()),
    })
    .map_err(|e| format!("encode view: {e}"))?;
    serde_json::from_slice(&host.post(&req)).map_err(|e| format!("decode view: {e}"))
}

#[test]
fn rc18_5c_01_power_number_emitted_for_character_rankings_and_finder() -> TestRes {
    let gd = shared_gd()?;
    let (session, db) = load_y200()?;

    let cv = build_character_detail(Some("p5267"), &session, &db, Some(&gd))
        .ok_or("missing p5267 CharacterView")?;
    assert_eq!(
        cv.combat_rating,
        Some(22.0),
        "p5267 combat_rating must emit power_number(raw_elo) == 22"
    );

    let rankings = build_rankings_with_data(None, 0, 500, &db, Some(&gd));
    assert!(!rankings.rows.is_empty());
    let top = &rankings.rows[0];
    assert_eq!(top.person_id, "p1994");
    assert_eq!(
        top.rating, 15_300_000.0,
        "rank #1 (p1994) must emit power_number == 15_300_000"
    );
    let raw_elo_of = |pid: &str| {
        db.ratings
            .get(pid)
            .and_then(|r| r.base.map(|b| b + r.offset.unwrap_or(0.0)).or(r.prev))
            .unwrap_or(0.0)
    };
    let mut prev_raw = f64::INFINITY;
    for row in &rankings.rows {
        assert!(
            row.rating >= 1.0,
            "RankingsView row {} must have positive power_number, got {}",
            row.person_id,
            row.rating
        );
        let raw = raw_elo_of(&row.person_id);
        assert!(
            raw <= prev_raw + 1e-9,
            "RankingsView sort order must stay monotonic on raw Elo ({} > {})",
            raw,
            prev_raw
        );
        prev_raw = raw;
    }

    let finder = build_character_finder_for(
        &CharacterFinderQuery {
            query: "",
            realm_filter: None,
            sect_filter: None,
            alive_only: true,
            offset: 0,
            limit: 500,
            person_ids: None,
            location_filter: None,
            in_active_drama: None,
            trait_filter: None,
            ..CharacterFinderQuery::default()
        },
        &db,
        Some(&session),
        true,
        Some(&gd),
    );
    assert!(!finder.rows.is_empty());
    let mut prev_finder_raw = f64::INFINITY;
    for row in &finder.rows {
        if let Some(r) = row.rating {
            assert!(
                r >= 1.0,
                "CharacterFinder row {} must have positive power_number, got {}",
                row.person_id,
                r
            );
            let raw = raw_elo_of(&row.person_id);
            assert!(
                raw <= prev_finder_raw + 1e-9,
                "CharacterFinder sort order must stay monotonic on raw Elo ({} > {})",
                raw,
                prev_finder_raw
            );
            prev_finder_raw = raw;
        }
    }
    Ok(())
}

#[test]
fn rc18_5c_02_inventory_excludes_planted_herbs_and_prices_unplanted_herbs() -> TestRes {
    let gd = shared_gd()?;
    let (session, mut db) = load_y200()?;

    let inv = build_inventory_with_graphs(
        InventoryQuery {
            filter: None,
            category: None,
            offset: 0,
            limit: 200,
        },
        &session,
        &db,
        Some(&gd),
        CompileGraphs::default(),
    );
    assert!(
        inv.items.iter().all(|c| !c.planted),
        "InventoryView must exclude planted Abode herbs (found planted items)"
    );
    assert!(
        !inv.items
            .iter()
            .any(|c| c.id == "i15805" || c.id == "i15806"),
        "planted herbs i15805/i15806 must not appear in InventoryView"
    );

    let unplanted_id = ItemId::from_u32(990_101).ok_or("item id")?;
    db.upsert_item(
        unplanted_id,
        ItemRecord {
            id: unplanted_id.to_string(),
            owner_id: Some("p5267".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("ngung_khi_thao".to_owned()),
            name: Some("Ngưng Khí Thảo".to_owned()),
            age: Some(1.0),
            value: None,
            plot: None,
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let inv2 = build_inventory_with_graphs(
        InventoryQuery {
            filter: None,
            category: Some("herb"),
            offset: 0,
            limit: 50,
        },
        &session,
        &db,
        Some(&gd),
        CompileGraphs::default(),
    );
    let card = inv2
        .items
        .iter()
        .find(|c| c.id == unplanted_id.to_string())
        .ok_or("missing unplanted herb card")?;
    let hdef = sim_rules::crafting::herbs::herb_def_from_gd(&gd, "ngung_khi_thao")
        .ok_or("missing ngung_khi_thao def")?;
    let eq = sim_rules::crafting::herbs::herb_equiv_params_from_gd(&gd);
    let expected =
        sim_core::gmath::round(sim_rules::crafting::herbs::value_at(&hdef, 1.0, eq)).max(1.0);
    assert!(
        card.value_lt > 0.0,
        "unplanted herb must have positive value_lt"
    );
    assert!(
        (card.value_lt - expected).abs() < 1e-6,
        "herb value_lt {} must match value_at {}",
        card.value_lt,
        expected
    );
    Ok(())
}

#[test]
fn rc18_5c_03_news_and_observer_resolve_l10n_domain_and_tk_before_raw_vi() -> TestRes {
    let gd = shared_gd()?;
    let (session, db) = load_y200()?;

    // Collect full EN & VI news feeds in pages so we can inspect e2796, e2795, e1201, e1210, e1249.
    let mut en_by_id = OrdMap::new();
    let mut vi_by_id = OrdMap::new();
    for offset in (0..3000_u32).step_by(500) {
        let en = build_news_feed_for_data(None, offset, 500, "en", Some("p5267"), &db, Some(&gd));
        let vi = build_news_feed_for_data(None, offset, 500, "vi", Some("p5267"), &db, Some(&gd));
        if en.rows.is_empty() {
            break;
        }
        for r in en.rows {
            en_by_id.insert(r.id, r.text_markup);
        }
        for r in vi.rows {
            vi_by_id.insert(r.id, r.text_markup);
        }
    }

    let check_en = |eid: &str, forbidden: &str| -> TestRes {
        let en_txt = en_by_id
            .get(eid)
            .ok_or_else(|| format!("missing {eid} in EN NewsView"))?;
        assert!(
            !en_txt.contains(forbidden),
            "{eid} in EN NewsView leaked raw VI '{forbidden}': {en_txt}"
        );
        Ok(())
    };
    // `T-084` / `RC-W4R2-10`: `e1201` (`data.news == false`) and `e1249` (`npc_event: true,
    // newsworthy: false, news: false`) are routine noise and MUST be excluded from NewsView,
    // while significant y200 replacements (`e2560`, `e1250`) appear localized in NewsView and
    // direct `localized_event_text_with_gd` still localizes `e1201` & `e1249` cleanly.
    assert!(
        !en_by_id.contains_key("e1201"),
        "non-significant e1201 (data.news == false) must be filtered out of NewsView"
    );
    assert!(
        !en_by_id.contains_key("e1249"),
        "non-significant e1249 (npc_event newsworthy == false) must be filtered out of NewsView"
    );
    check_en("e2796", "cảm nhận linh khí")?;
    check_en("e2795", "rao bán")?;
    check_en("e2560", "đã tọa hóa")?;
    check_en("e1210", "trở mặt thành thù")?;
    check_en("e1250", "tranh chấp")?;

    assert!(
        vi_by_id
            .get("e2796")
            .is_some_and(|s| s.contains("cảm nhận linh khí")),
        "e2796 in VI NewsView must remain Vietnamese"
    );
    assert!(
        vi_by_id
            .get("e2560")
            .is_some_and(|s| s.contains("đã tọa hóa")),
        "e2560 in VI NewsView must remain Vietnamese"
    );

    let e1201_ev = db
        .events
        .get(EventId::from_u32(1201).ok_or("e1201 id")?)
        .ok_or("e1201 missing from y200 db.events")?;
    let e1201_en = localized_event_text_with_gd(e1201_ev, "en", Some(&gd));
    let e1201_vi = localized_event_text_with_gd(e1201_ev, "vi", Some(&gd));
    assert!(
        !e1201_en.contains("đã tọa hóa"),
        "e1201 direct EN leaked raw VI: {e1201_en}"
    );
    assert!(
        e1201_vi.contains("đã tọa hóa"),
        "e1201 direct VI must remain Vietnamese: {e1201_vi}"
    );
    let e1249_ev = db
        .events
        .get(EventId::from_u32(1249).ok_or("e1249 id")?)
        .ok_or("e1249 missing from y200 db.events")?;
    let e1249_en = localized_event_text_with_gd(e1249_ev, "en", Some(&gd));
    assert!(
        !e1249_en.contains("tỷ thí tu luyện"),
        "e1249 direct EN leaked raw VI: {e1249_en}"
    );

    let dash_en = build_observer_dashboard_with_gd(
        &ObserverDashboardParams {
            year: 1202,
            season: 0,
            observer_mode: true,
            sandbox_enabled: false,
            storyteller_preset: "standard",
            locale: "en",
            watched_targets: &OrdMap::new(),
            pinned_replays: &[],
            db: &db,
        },
        Some(&session),
        Some(&gd),
    );
    assert!(dash_en.recent_headlines.len() >= 2);
    for h in &dash_en.recent_headlines[..2] {
        assert!(
            !h.contains("cảm nhận linh khí") && !h.contains("rao bán"),
            "ObserverDashboard recent_headlines leaked raw VI on EN: {h}"
        );
    }

    // Verify host_dispatch wires `game_data` into `ViewReq::NewsFeed`.
    let mut host = load_y200_host(gd)?;
    let reply = post_view(
        &mut host,
        ViewReq::NewsFeed {
            category: None,
            offset: 0,
            limit: 10,
            query: None,
            major_only: None,
            watched_only: None,
        },
        "en",
    )?;
    match reply {
        Reply::NewsFeed(nv) => {
            let e2796 = nv
                .rows
                .iter()
                .find(|r| r.id == "e2796")
                .ok_or("missing e2796 in dispatched NewsFeed")?;
            assert!(
                !e2796.text_markup.contains("cảm nhận linh khí"),
                "dispatched NewsFeed leaked raw VI: {}",
                e2796.text_markup
            );
        }
        other => return Err(format!("expected NewsFeed reply, got {other:?}")),
    }
    Ok(())
}

#[test]
fn rc18_5c_04_sect_member_rank_emits_canonical_slugs_no_bilingual_glossary() -> TestRes {
    let gd = shared_gd()?;
    let (session, db) = load_y200()?;

    let sect = build_sect_detail_with_data(Some("s1"), &session, &db, Some(&gd))
        .ok_or("missing s1 SectView")?;
    assert!(!sect.members.is_empty());
    let valid = [
        "tong_chu",
        "pho_tong_chu",
        "thai_thuong",
        "retired_head",
        "truong_lao",
        "khach_khanh",
        "chan_truyen",
        "chap_su",
        "noi_mon",
        "ngoai_mon",
        "tap_dich",
    ];
    for m in &sect.members {
        assert!(
            !m.rank.contains('(') && !m.rank.to_ascii_lowercase().contains("sect head"),
            "SectMemberRowDto.rank leaked bilingual glossary string: {}",
            m.rank
        );
        assert!(
            valid.contains(&m.rank.as_str()),
            "unexpected non-canonical rank slug '{}' on {}",
            m.rank,
            m.person_id
        );
    }
    Ok(())
}

#[test]
fn rc18_5c_05_title_origins_localized_across_en_vi_zh() -> TestRes {
    let gd = shared_gd()?;
    let session = SessionState::default();
    let db = WorldDb::new();

    let build = |locale: &str| {
        build_title_state_localized(&TitleStateParams {
            year: 1200,
            season: 0,
            seed: 42,
            storyteller_preset: "standard",
            locale,
            session: &session,
            db: &db,
            gd: Some(&gd),
        })
    };
    let find_tan_tu = |v: sim_api::TitleStateView| {
        v.origins
            .into_iter()
            .find(|o| o.origin_id == "tan_tu")
            .ok_or_else(|| "missing tan_tu origin".to_owned())
    };

    let en = find_tan_tu(build("en"))?;
    let vi = find_tan_tu(build("vi"))?;
    let zh = find_tan_tu(build("zh_CN"))?;

    assert_eq!(en.name, "Rogue Cultivator");
    assert!(
        en.summary.contains("cultivation path"),
        "EN tan_tu summary unexpected: {}",
        en.summary
    );
    assert_eq!(vi.name, "Tán tu");
    assert!(
        vi.summary.contains("tiên đồ") && !vi.summary.contains("Nobody"),
        "VI tan_tu summary leaked English: {}",
        vi.summary
    );
    assert_eq!(zh.name, "散修");
    assert!(
        zh.summary.contains("仙途"),
        "ZH tan_tu summary unexpected: {}",
        zh.summary
    );
    Ok(())
}

#[test]
fn rc18_5c_06_default_practice_duel_picks_same_realm_peer_not_patriarch() -> TestRes {
    let gd = shared_gd()?;
    let mut host = load_y200_host(gd)?;

    let reply = post_cmd(
        &mut host,
        Command::RunPracticeFight {
            opponent_id: None,
            seed: sim_api::U64Str::from_u64(777),
            opponent_tier: None,
            exclude_consumables: None,
        },
        "en",
    )?;
    match reply {
        Reply::FightPlayback(fp) => {
            assert_eq!(fp.side_a.person_id.as_deref(), Some("p5267"));
            assert_eq!(fp.side_a.realm_index, 0);
            assert_ne!(
                fp.side_b.person_id.as_deref(),
                Some("p1"),
                "default opponent must not be Nascent Soul patriarch p1"
            );
            assert_eq!(
                fp.side_b.realm_index, 0,
                "default opponent must be a same-realm peer (realm 0), got {}",
                fp.side_b.realm_index
            );
            let opp_pid = fp
                .side_b
                .person_id
                .as_deref()
                .ok_or("missing opponent id")?
                .parse::<PersonId>()
                .map_err(|e| format!("parse opp id: {e}"))?;
            let opp = host.db().people.get(opp_pid).ok_or("missing opp record")?;
            assert!(!opp.is_beast, "default opponent must not be a beast");
            assert_eq!(
                opp.location_id.as_deref(),
                Some("l51"),
                "default opponent should be colocated at l51"
            );
        }
        other => return Err(format!("expected FightPlayback, got {other:?}")),
    }
    Ok(())
}

#[test]
fn rc18_5c_07_market_tier1_only_evergreen_vi_and_modal_lock_hint_fallback() -> TestRes {
    let gd = shared_gd()?;
    sim_world::economy::init_economy_from_gd(&gd);
    let (mut session, mut db) = load_y200()?;

    // (1) MarketView excludes Tier-2+ artifact4..6.
    let mv = build_market_detail_for_locale(Some("l51"), &session, &db, Some(&gd), "en");
    for excluded in ["artifact4", "artifact5", "artifact6"] {
        assert!(
            !mv.prices.iter().any(|p| p.good_id == excluded),
            "MarketView must exclude {excluded}"
        );
    }

    // (2) `evergreen_beast_tide_defense` routes through `localize_quest_json` even on `Lang::Vi`.
    let mut q_fields = OrdMap::new();
    q_fields.insert("id".to_owned(), json!("q_evg_1"));
    q_fields.insert(
        "template_id".to_owned(),
        json!("evergreen_beast_tide_defense"),
    );
    q_fields.insert("status".to_owned(), json!("active"));
    q_fields.insert("person_id".to_owned(), json!("p5267"));
    q_fields.insert("place_id".to_owned(), json!("l51"));
    q_fields.insert("title".to_owned(), json!("Repel beast tide (Ngư Ca Xuyên)"));
    q_fields.insert(
        "objective".to_owned(),
        json!("Defend l51 against beast tide."),
    );
    db.quests.insert(
        "q_evg_1".to_owned(),
        QuestRecord {
            id: "q_evg_1".to_owned(),
            fields: q_fields,
        },
    );
    let q_vi = build_quests_state_for_locale(&session, &db, Some(&gd), "vi");
    let q_en = build_quests_state_for_locale(&session, &db, Some(&gd), "en");
    let row_vi = q_vi
        .active_quests
        .iter()
        .find(|q| q.quest_id == "q_evg_1")
        .ok_or("missing q_evg_1 in VI")?;
    let row_en = q_en
        .active_quests
        .iter()
        .find(|q| q.quest_id == "q_evg_1")
        .ok_or("missing q_evg_1 in EN")?;
    assert!(
        row_vi.title.contains("thú triều") || row_vi.title.contains("Đẩy lùi"),
        "VI evergreen quest must localize to Vietnamese, got: {}",
        row_vi.title
    );
    assert!(
        row_en.title.to_ascii_lowercase().contains("beast tide") || row_en.title.contains("Repel"),
        "EN evergreen quest must localize to English, got: {}",
        row_en.title
    );

    // (3) Locked event choice carrying only `lock_hint_vi`/`lock_hint_en` emits non-empty `hint`.
    session.pending_event = json!({
        "template_id": "custom_locked_test",
        "title": "Locked Gate",
        "text": "A ward bars entry.",
        "choices": [
            {
                "id": "c0",
                "label": "Force the gate",
                "disabled": true,
                "lock_hint_vi": "Cần 50 linh thạch",
                "lock_hint_en": "Requires 50 Spirit Stones"
            }
        ]
    });
    let modal_vi = build_pending_modal_with_locale(&session, &db, Some(&gd), "vi");
    let modal_en = build_pending_modal_with_locale(&session, &db, Some(&gd), "en");
    match (modal_vi.payload, modal_en.payload) {
        (
            PendingModalPayload::Event { choices: c_vi, .. },
            PendingModalPayload::Event { choices: c_en, .. },
        ) => {
            assert_eq!(c_vi[0].hint.as_deref(), Some("Cần 50 linh thạch"));
            assert_eq!(c_en[0].hint.as_deref(), Some("Requires 50 Spirit Stones"));
        }
        other => return Err(format!("expected Event modal payloads, got {other:?}")),
    }
    Ok(())
}

#[test]
fn rc18_5c_08_world_legends_great_powers_excludes_minor_sects() -> TestRes {
    let (session, db) = load_y200()?;
    let wl = build_world_legends_for(1202, "en", &db, Some(&session), true);

    assert_eq!(
        wl.great_powers.len(),
        7,
        "WorldLegendsView.great_powers must contain only the 7 Great Sects, got {}",
        wl.great_powers.len()
    );
    for gp in &wl.great_powers {
        let sid = gp
            .sect_id
            .parse()
            .map_err(|e| format!("parse sect id {}: {e}", gp.sect_id))?;
        let s = db.sects.get(sid).ok_or("missing sect")?;
        assert_eq!(
            s.kind.as_deref(),
            Some("great"),
            "non-great sect '{}' leaked into great_powers",
            s.name
        );
    }
    Ok(())
}

#[test]
fn rc18_5c_09_stage1_dan_lo_grants_seat_divider_in_workshop_view() -> TestRes {
    let gd = shared_gd()?;
    let (session, mut db) = load_y200()?;

    let pid: PersonId = "p5267".parse().map_err(|e| format!("pid: {e}"))?;
    if let Some(p) = db.people.get_mut(pid) {
        p.location_id = Some("l51".to_owned());
    }
    let at_plain =
        build_refining_detail_with_graphs(&session, &db, Some(&gd), CompileGraphs::default());

    let plain_alch = at_plain
        .recipes
        .iter()
        .find(|r| {
            r.category == "alchemy"
                && r.kiln_fee_lt > 0.0
                && r.success_rate > 0.0
                && r.success_rate < 0.99
        })
        .ok_or("missing bounded paid alchemy recipe")?;

    // Move to l12 (standing Stage-1 dan_lo, s14 openness=2, outsider F5 fee = +30 LT).
    if let Some(p) = db.people.get_mut(pid) {
        p.location_id = Some("l12".to_owned());
    }
    // With low purse (< plain_fuel + 30 LT), kiln falls back to 0 LT fee while still granting seat divider.
    let cur_bal = db.ledger.balance(&sim_state::Holder::Player);
    if cur_bal > 0.0 {
        let _ = db.ledger.burn(
            &sim_state::Holder::Player,
            cur_bal,
            &sim_state::MoneyCause::Custom("test_reset".to_owned()),
        );
    }
    let _ = db.ledger.mint(
        &sim_state::Holder::Player,
        plain_alch.kiln_fee_lt,
        &sim_state::MoneyCause::Custom("test_low".to_owned()),
    );
    let at_dan_lo_low =
        build_refining_detail_with_graphs(&session, &db, Some(&gd), CompileGraphs::default());
    let dan_lo_low = at_dan_lo_low
        .recipes
        .iter()
        .find(|r| r.category == "alchemy" && r.recipe_id == plain_alch.recipe_id)
        .ok_or("missing matching alchemy recipe at l12 (low purse)")?;
    assert!(
        dan_lo_low.success_rate > plain_alch.success_rate + 1e-6,
        "Stage-1 dan_lo at l12 must raise alchemy success_rate ({} vs {})",
        dan_lo_low.success_rate,
        plain_alch.success_rate
    );
    assert!(
        (dan_lo_low.kiln_fee_lt - plain_alch.kiln_fee_lt).abs() < 1e-6,
        "low-purse fallback at Stage-1 dan_lo must quote 0 LT fee ({} vs {})",
        dan_lo_low.kiln_fee_lt,
        plain_alch.kiln_fee_lt
    );

    // IC-W19-DANLO: with funded purse (>= plain_fuel + 30 LT), Stage-1 dan_lo quotes exact
    // 1.0x base fuel (no Stage-3 discount) + 30 LT Formula F5 outsider kiln fee.
    let _ = db.ledger.mint(
        &sim_state::Holder::Player,
        500.0,
        &sim_state::MoneyCause::Custom("test_fund".to_owned()),
    );
    let at_dan_lo_funded =
        build_refining_detail_with_graphs(&session, &db, Some(&gd), CompileGraphs::default());
    let dan_lo_funded = at_dan_lo_funded
        .recipes
        .iter()
        .find(|r| r.category == "alchemy" && r.recipe_id == plain_alch.recipe_id)
        .ok_or("missing matching alchemy recipe at l12 (funded)")?;
    assert!(
        (dan_lo_funded.kiln_fee_lt - (plain_alch.kiln_fee_lt + 30.0)).abs() < 1e-6,
        "funded Stage-1 dan_lo must quote plain_fuel + 30 LT F5 fee ({} vs {} + 30)",
        dan_lo_funded.kiln_fee_lt,
        plain_alch.kiln_fee_lt
    );
    Ok(())
}

#[test]
fn rc18_5c_10_abode_known_herbs_gated_by_realm_seed_catalog() -> TestRes {
    let gd = shared_gd()?;
    let (session, mut db) = load_y200()?;
    let pid: PersonId = "p5267".parse().map_err(|e| format!("pid: {e}"))?;

    let caps: Vec<i64> = gd
        .session_actions
        .sections
        .get("field")
        .and_then(|f| f.get("seed_rarity_by_realm"))
        .and_then(DataVal::as_list)
        .map(|l| l.iter().filter_map(DataVal::as_i64).collect())
        .unwrap_or_default();
    assert!(!caps.is_empty(), "seed_rarity_by_realm must be configured");

    // Realm 0
    let r0 = build_abode_detail_with_data(&session, &db, Some(&gd));
    assert!(!r0.known_herbs.is_empty() && r0.known_herbs.len() < 28);
    for hid in &r0.known_herbs {
        let hdef = sim_rules::crafting::herbs::herb_def_from_gd(&gd, hid)
            .ok_or_else(|| format!("missing herb def {hid}"))?;
        assert!(
            sim_rules::crafting::herbs::is_seed_allowed_at_realm(&hdef, 0, &caps),
            "Realm-0 known_herbs leaked disallowed herb {hid} (rarity {})",
            hdef.rarity
        );
    }
    // Verify all 5 basic herbs are included at Realm 0.
    for (_, key, _) in gd.items_herbs.herbs.iter() {
        let hdef = sim_rules::crafting::herbs::herb_def_from_gd(&gd, key)
            .ok_or_else(|| format!("missing herb def {key}"))?;
        if sim_rules::crafting::herbs::is_basic_herb(&hdef) {
            assert!(
                r0.known_herbs.iter().any(|k| k == key),
                "basic herb {key} missing from Realm-0 known_herbs"
            );
        }
    }

    // Realm 4 includes all 28 herbs.
    if let Some(p) = db.people.get_mut(pid) {
        p.realm_index = 4;
    }
    let r4 = build_abode_detail_with_data(&session, &db, Some(&gd));
    assert_eq!(r4.known_herbs.len(), 28);
    Ok(())
}

#[test]
fn rc18_5c_11_tribulation_detail_localized_en_vi_zh() -> TestRes {
    let gd = shared_gd()?;
    let (session, db) = load_y200()?;

    let en = build_tribulation_detail_localized(&session, &db, Some(&gd), "en");
    let vi = build_tribulation_detail_localized(&session, &db, Some(&gd), "vi");
    let zh = build_tribulation_detail_localized(&session, &db, Some(&gd), "zh_CN");

    assert_eq!(en.target_realm_name, "Foundation Establishment");
    assert_eq!(vi.target_realm_name, "Trúc Cơ");
    assert_eq!(zh.target_realm_name, "筑基");

    assert!(en.boss_name.contains("Foundation Establishment"));
    assert!(vi.boss_name.contains("Đột Phá Trúc Cơ"));
    assert!(zh.boss_name.contains("筑基"));

    for (loc, v) in [("en", &en), ("vi", &vi), ("zh_CN", &zh)] {
        assert!(
            v.prep_notes.iter().all(|n| !n.contains("tam_ma")),
            "{loc} prep_notes leaked raw tam_ma: {:?}",
            v.prep_notes
        );
    }
    assert!(en.prep_notes.iter().any(|n| n.contains("Tâm Ma")));
    assert!(vi.prep_notes.iter().any(|n| n.contains("Trang bị phù lục")));
    assert!(zh.prep_notes.iter().any(|n| n.contains("突破前")));

    // Verify host_dispatch plumbs settings.locale into ViewReq::TribulationDetail.
    let mut host = load_y200_host(gd)?;
    let _ = post_cmd(
        &mut host,
        Command::UpdateSettings {
            settings: sim_api::SettingsPatch {
                locale: Some("vi".to_owned()),
                ..sim_api::SettingsPatch::default()
            },
        },
        "vi",
    )?;
    match post_view(&mut host, ViewReq::TribulationDetail, "vi")? {
        Reply::TribulationDetail(tv) => {
            assert_eq!(tv.target_realm_name, "Trúc Cơ");
            assert!(tv.prep_notes.iter().any(|n| n.contains("Tâm Ma")));
        }
        other => return Err(format!("expected TribulationDetail, got {other:?}")),
    }
    Ok(())
}

#[test]
fn rc18_5c_12_province_tooltip_population_matches_breakdown_precision() -> TestRes {
    let mut db = WorldDb::new();
    let cases = [
        (1_u32, 1.25_f64, "1.25"),
        (2, 0.04, "0.04"),
        (3, 150.0, "150"),
    ];
    for (num, pop, _) in cases {
        let vid = ProvinceId::from_u32(num).ok_or("vid")?;
        let lid = PlaceId::from_u32(num).ok_or("lid")?;
        db.upsert_place(
            lid,
            PlaceRecord {
                id: format!("l{num}"),
                name: format!("Town {num}"),
                region_id: Some("r1".to_owned()),
                ..PlaceRecord::default()
            },
        );
        db.provinces.insert(
            vid,
            ProvinceRecord {
                id: format!("v{num}"),
                name: format!("Prov {num}"),
                region_id: "r1".to_owned(),
                population: Some(pop),
                production_total: Some(120.0),
                places: vec![format!("l{num}")],
                ..ProvinceRecord::default()
            },
        );
    }

    for locale in ["en", "vi", "zh_CN"] {
        let settings = SettingsView {
            locale: locale.to_owned(),
            ..SettingsView::default()
        };
        for (num, pop, expected) in cases {
            let tip =
                build_tooltip_detail_for(&format!("prov:v{num}"), &settings, None, true, &db, None);
            assert!(
                tip.body_markup.contains(expected),
                "locale {locale} prov v{num} ({pop}) tooltip body must contain '{expected}', got: {}",
                tip.body_markup
            );
            let bd = tip.breakdown.ok_or("missing province breakdown")?;
            assert!((bd.total - pop).abs() < 1e-9);
        }
    }
    Ok(())
}
