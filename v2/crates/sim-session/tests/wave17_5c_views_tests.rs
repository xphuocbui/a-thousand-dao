//! Wave 17 Sub-Lane `5C-views` regression tests (`RC17-5C-01..12`, `IC-W17-M3-01..10`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, PendingModalPayload, Reply, SettingsView, U64Str, ViewReq, WireRequest};
use sim_core::{EventId, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{
    DataVal, FsAssetSource, GameData, GreatProjectRecord, ItemRecord, PersonRecord, PlaceRecord,
    SectRecord, SkillEntryRecord,
};
use sim_rules::crafting::refinery::{
    OP_CUSTOM, OP_NAMED, RefineRequest, grade_power_mults_from_gd, recipe_quote_gd,
    tier_value_scales_from_gd,
};
use sim_session::SimHost;
use sim_session::views::character::{InventoryQuery, build_inventory_with_graphs};
use sim_session::views::craft_abode::{build_auction_detail, build_refining_detail_with_graphs};
use sim_session::views::dao::{build_dao_do_state, build_signals_from_person};
use sim_session::views::fight::fight_compile::CompileGraphs;
use sim_session::views::lifecycle::{
    build_codex_state_with_locale, build_pending_modal_with_locale, build_tribulation_detail,
};
use sim_session::views::observer_god::{ObserverDashboardParams, build_observer_dashboard_for};
use sim_session::views::story::{
    build_news_feed_for, build_quests_state_for_locale, build_wiki_index, localized_event_text,
};
use sim_session::views::tooltips::build_tooltip_detail_for;
use sim_session::views::world::build_market_detail_for_locale;
use sim_state::{Holder, MoneyCause, SessionState, WorldDb, import_godot_json_save};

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

fn post_cmd(host: &mut SimHost, command: Command) -> Result<Reply, String> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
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

fn make_player_world() -> Result<(SessionState, WorldDb, PersonId), String> {
    let mut db = WorldDb::default();
    let pid = PersonId::from_u32(1).ok_or("p1")?;
    let lid = PlaceId::from_u32(1).ok_or("l1")?;
    db.upsert_place(
        lid,
        PlaceRecord {
            id: lid.to_string(),
            name: "Thanh Phong Thị".to_owned(),
            ..PlaceRecord::default()
        },
    );
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: "Lâm Vũ".to_owned(),
            is_player: true,
            alive: true,
            realm_index: 0,
            level: 10,
            location_id: Some(lid.to_string()),
            ..PersonRecord::default()
        },
    );
    let session = SessionState {
        player_id: pid.to_string(),
        ..SessionState::default()
    };
    Ok((session, db, pid))
}

#[test]
fn rc17_5c_01_dao_and_modal_glimpse_way_id_none_for_multi_offer_fixed_only() -> TestRes {
    let gd = shared_gd()?;
    let (mut session, db, _) = make_player_world()?;

    // Multi-offer glimpse (even if legacy save stamped `"way_id"`) MUST emit `None`.
    session.pending_way_glimpse = json!({
        "offers": ["hoa", "kiem", "tran_array"],
        "way_id": "hoa",
        "rerolls_used": 0
    });
    let dao = build_dao_do_state(None, &session, &db, Some(&gd), None, None).ok_or("dao view")?;
    assert_eq!(dao.pending_glimpse_way_id, None);
    let modal = build_pending_modal_with_locale(&session, &db, Some(&gd), "en");
    match modal.payload {
        PendingModalPayload::WayGlimpse { way_id, offers } => {
            assert_eq!(way_id, None);
            assert_eq!(offers.len(), 3);
        }
        other => return Err(format!("expected WayGlimpse, got {other:?}")),
    }

    // Fixed single-way grants (`fixed_offer: true`, `tribulation_reward`, 1-offer `dao_slip`).
    for case in [
        json!({ "fixed_offer": true, "way_id": "kiem", "offers": ["kiem"] }),
        json!({ "slot_key": "tribulation_reward", "way_id": "kiem", "offers": ["kiem"] }),
        json!({ "source_event": "dao_slip:s1", "way_id": "kiem", "offers": ["kiem"] }),
    ] {
        session.pending_way_glimpse = case;
        let dao_fixed =
            build_dao_do_state(None, &session, &db, Some(&gd), None, None).ok_or("dao fixed")?;
        assert_eq!(dao_fixed.pending_glimpse_way_id.as_deref(), Some("kiem"));
        let modal_fixed = build_pending_modal_with_locale(&session, &db, Some(&gd), "en");
        match modal_fixed.payload {
            PendingModalPayload::WayGlimpse { way_id, .. } => {
                assert_eq!(way_id.as_deref(), Some("kiem"));
            }
            other => return Err(format!("expected fixed WayGlimpse, got {other:?}")),
        }
    }
    Ok(())
}

#[test]
fn rc17_5c_02_news_and_observer_expand_tk_prose_and_filter_hidden_chronicles() -> TestRes {
    let (session, db) = load_y200()?;

    let news_en = build_news_feed_for(None, 0, 500, "en", Some(&session.player_id), &db);
    let news_vi = build_news_feed_for(None, 0, 500, "vi", Some(&session.player_id), &db);
    assert!(news_en.total > 0);
    assert!(
        news_en
            .rows
            .iter()
            .all(|r| !r.text_markup.trim().is_empty()),
        "NewsView EN must contain 0 empty rows"
    );
    assert!(
        news_vi
            .rows
            .iter()
            .all(|r| !r.text_markup.trim().is_empty()),
        "NewsView VI must contain 0 empty rows"
    );
    // `T-084` / `RC-W4R2-10`: `e2789` (`history.tie_end.evicted`, `data.news == ""`,
    // `bio_visible: false`) is non-significant noise and MUST be excluded from NewsView,
    // while significant hydrated `text_key` prose (e.g. `e2638`) appears localized in NewsView
    // and `e2789` itself still localizes cleanly via `localized_event_text`.
    assert!(
        !news_en.rows.iter().any(|r| r.id == "e2789"),
        "non-significant e2789 (data.news == \"\") must be filtered out of EN NewsView"
    );
    assert!(
        !news_vi.rows.iter().any(|r| r.id == "e2789"),
        "non-significant e2789 (data.news == \"\") must be filtered out of VI NewsView"
    );
    let e2638_en = news_en
        .rows
        .iter()
        .find(|r| r.id == "e2638")
        .ok_or("significant e2638 missing from EN NewsView")?;
    assert!(e2638_en.text_markup.contains("Phan Thịnh"));
    assert!(e2638_en.text_markup.contains("Khuyết Lạc Vụ"));
    let e2638_vi = news_vi
        .rows
        .iter()
        .find(|r| r.id == "e2638")
        .ok_or("significant e2638 missing from VI NewsView")?;
    assert!(e2638_vi.text_markup.contains("Phan Thịnh"));
    assert_ne!(e2638_en.text_markup, e2638_vi.text_markup);

    let e2789_ev = db
        .events
        .get(EventId::from_u32(2789).ok_or("e2789 id")?)
        .ok_or("e2789 missing from y200 db.events")?;
    let e2789_en_txt = localized_event_text(e2789_ev, "en");
    let e2789_vi_txt = localized_event_text(e2789_ev, "vi");
    assert!(e2789_en_txt.contains("Tô Bình Chu"));
    assert!(e2789_en_txt.contains("Phùng Lục Ý"));
    assert!(e2789_vi_txt.contains("Tô Bình Chu"));
    assert_ne!(e2789_en_txt, e2789_vi_txt);

    let hidden_texts: Vec<String> = db
        .events
        .iter()
        .filter_map(|(_, ev)| {
            let is_secret = ev
                .data
                .as_ref()
                .and_then(|d| d.get("secret"))
                .and_then(Value::as_bool)
                == Some(true);
            let uncovered = ev
                .data
                .as_ref()
                .and_then(|d| d.get("uncovered"))
                .and_then(Value::as_bool)
                == Some(true);
            (is_secret && !uncovered && !ev.text.trim().is_empty()).then(|| ev.text.clone())
        })
        .collect();
    assert!(
        !hidden_texts.is_empty(),
        "y200 should have secret chronicles"
    );

    let dash = build_observer_dashboard_for(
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
    );
    assert_eq!(dash.recent_headlines.len(), 12);
    assert!(
        dash.recent_headlines.iter().all(|h| !h.trim().is_empty()),
        "recent_headlines must contain 0 empty entries"
    );
    for secret in &hidden_texts {
        assert!(
            !dash.recent_headlines.iter().any(|h| h == secret),
            "secret chronicle leaked into recent_headlines: {secret}"
        );
    }
    Ok(())
}

#[test]
fn rc17_5c_03_market_view_artifact1_3_tier1_only_and_excludes_artifact4_6() -> TestRes {
    let gd = shared_gd()?;
    sim_world::economy::init_economy_from_gd(&gd);
    let (session, db) = load_y200()?;
    let cat =
        sim_world::economy::goods::goods_catalogue().ok_or("goods catalogue not initialized")?;

    let mv = build_market_detail_for_locale(Some("l51"), &session, &db, Some(&gd), "en");
    // RC18-5C-07 (`IC-W18-M2-01`): Tier-1 bulk shelves exclude Tier-2+ `artifact4..6`.
    for excluded in ["artifact4", "artifact5", "artifact6"] {
        assert!(
            cat.class_good(excluded).is_none(),
            "goods_catalogue must exclude Tier-2 bulk class {excluded}"
        );
        assert!(
            !mv.prices.iter().any(|p| p.good_id == excluded),
            "l51 MarketView must exclude Tier-2 bulk class {excluded}"
        );
    }
    let mut checked_tier1 = 0_usize;
    for cid in ["artifact1", "artifact2", "artifact3"] {
        let Some(spec) = cat.class_good(cid) else {
            continue;
        };
        assert!(
            spec.tier <= 1 && spec.grade <= 2,
            "{cid} must stay Tier-1 common gear (tier={}, grade={})",
            spec.tier,
            spec.grade
        );
        let Some(row) = mv.prices.iter().find(|p| p.good_id == cid) else {
            continue;
        };
        checked_tier1 += 1;
        assert!((row.base_value_lt - spec.unit_value.max(1.0)).abs() < 1e-6);
        let expected_qty = if row.stock <= 0.0 {
            0
        } else {
            (row.stock / spec.unit_value.max(1.0)).floor().max(0.0) as u32
        };
        assert_eq!(
            row.max_buy_qty, expected_qty,
            "max_buy_qty mismatch for {cid}"
        );
    }
    assert!(
        checked_tier1 >= 2,
        "expected >= 2 Tier-1 artifact classes on l51 MarketView, got {checked_tier1}"
    );
    Ok(())
}

#[test]
fn rc17_5c_04_wiki_and_tooltips_use_wiki_fields_never_leak_rule_c_notes() -> TestRes {
    let gd = shared_gd()?;
    let (session, db, _) = make_player_world()?;

    for locale in ["en", "vi", "zh_CN"] {
        let wiki = build_wiki_index(None, Some("glossary"), locale, Some(&gd));
        assert!(!wiki.entries.is_empty());
        for entry in &wiki.entries {
            assert!(
                !entry.body_markup.contains("Rule C") && !entry.body_markup.contains("msgctxt"),
                "wiki glossary/{} leaked internal notes in {locale}: {}",
                entry.slug,
                entry.body_markup
            );
        }
        let tu_vi_wiki = wiki
            .entries
            .iter()
            .find(|e| e.slug == "glossary/tu_vi")
            .ok_or("missing glossary/tu_vi")?;
        assert!(
            !tu_vi_wiki.body_markup.trim().is_empty(),
            "glossary/tu_vi body should be non-empty in {locale}"
        );
        let settings = SettingsView {
            locale: locale.to_owned(),
            ..SettingsView::default()
        };
        for slug in ["tu_vi", "ket_dan", "luyen_khi", "dao_do"] {
            let tip =
                build_tooltip_detail_for(slug, &settings, Some(&session), false, &db, Some(&gd));
            assert!(
                !tip.body_markup.contains("Rule C") && !tip.body_markup.contains("msgctxt"),
                "tooltip {slug} leaked internal notes in {locale}: {}",
                tip.body_markup
            );
            assert!(
                !tip.body_markup.trim().is_empty(),
                "tooltip {slug} body should be non-empty in {locale}"
            );
        }
    }
    let wiki_en = build_wiki_index(None, Some("glossary"), "en", Some(&gd));
    let wiki_vi = build_wiki_index(None, Some("glossary"), "vi", Some(&gd));
    let tu_vi_en = wiki_en
        .entries
        .iter()
        .find(|e| e.slug == "glossary/tu_vi")
        .ok_or("tu_vi en")?;
    let tu_vi_vi = wiki_vi
        .entries
        .iter()
        .find(|e| e.slug == "glossary/tu_vi")
        .ok_or("tu_vi vi")?;
    assert_ne!(tu_vi_en.body_markup, tu_vi_vi.body_markup);
    Ok(())
}

#[test]
fn rc17_5c_05_fight_autopsy_dealt_excludes_ward_paid_and_healed() -> TestRes {
    let gd = shared_gd()?;
    let mut host = load_y200_host(gd)?;

    let reply = post_cmd(
        &mut host,
        Command::RunPracticeFight {
            opponent_id: None,
            seed: U64Str::from_u64(42),
            opponent_tier: None,
            exclude_consumables: None,
        },
    )?;
    let fp = match reply {
        Reply::FightPlayback(fp) => fp,
        other => return Err(format!("expected FightPlayback, got {other:?}")),
    };
    assert_eq!(fp.autopsy.len(), 2, "autopsy must preserve strict len == 2");
    assert!((fp.autopsy[0].total - fp.side_a.dealt).abs() < 1e-6);
    assert!((fp.autopsy[1].total - fp.side_b.dealt).abs() < 1e-6);
    for bd in &fp.autopsy {
        assert!(
            bd.steps
                .iter()
                .all(|s| s.label_key != "ward_paid" && s.label_key != "healed"),
            "autopsy '{}' must not include ward_paid or healed: {:?}",
            bd.label_key,
            bd.steps
        );
    }
    Ok(())
}

#[test]
fn rc17_5c_06_auction_detail_sorts_open_sessions_first() -> TestRes {
    let (session, db) = load_y200()?;
    let view = build_auction_detail(&session, &db);
    assert!(!view.auctions.is_empty());
    assert_eq!(view.active_auction_id.as_deref(), Some("c11"));
    assert_eq!(view.auctions[0].auction_id, "c11");
    assert_eq!(view.auctions[0].status, "open");

    let rank = |st: &str| match st {
        "open" | "live" => 0_u8,
        "announced" => 1_u8,
        _ => 2_u8,
    };
    for pair in view.auctions.windows(2) {
        let a = &pair[0];
        let b = &pair[1];
        let key_a = (rank(&a.status), a.year, a.season, a.auction_id.as_str());
        let key_b = (rank(&b.status), b.year, b.season, b.auction_id.as_str());
        assert!(
            key_a <= key_b,
            "auctions out of order: {:?} > {:?}",
            key_a,
            key_b
        );
    }
    Ok(())
}

#[test]
fn rc17_5c_07_codex_achievements_localized_en_and_zh_preserving_fog_mask() -> TestRes {
    let gd = shared_gd()?;
    let (session, db, _) = make_player_world()?;

    let en = build_codex_state_with_locale(&session, &db, Some(&gd), "en");
    let vi = build_codex_state_with_locale(&session, &db, Some(&gd), "vi");
    let zh = build_codex_state_with_locale(&session, &db, Some(&gd), "zh_CN");

    assert_eq!(en.achievement_rows.len(), 50);
    let find_ach = |rows: &[sim_api::CodexAchievementDto], id: &str| -> Result<String, String> {
        rows.iter()
            .find(|a| a.id == id)
            .map(|a| a.name.clone())
            .ok_or_else(|| format!("missing achievement {id}"))
    };
    assert_eq!(
        find_ach(&en.achievement_rows, "truc_co")?,
        "Foundation Established"
    );
    assert_eq!(
        find_ach(&vi.achievement_rows, "truc_co")?,
        "Trúc Cơ Thành Công"
    );
    assert_eq!(find_ach(&zh.achievement_rows, "truc_co")?, "筑基成功");

    // Every single one of the 50 EN rows must match the EN overlay (not raw VI).
    for row in &en.achievement_rows {
        let expected = gd
            .l10n_str("en", "meta_achievements", &row.id, "name")
            .ok_or_else(|| format!("missing en l10n for achievement {}", row.id))?;
        assert_eq!(row.name, expected);
    }

    // Fog mask invariant preserved (`wave15_5c_views_fog.rs:684`, `wave16_5c_codex_ach.rs:163`).
    assert!(en.entries.iter().any(|e| e.state == "unknown"));
    assert!(
        en.entries
            .iter()
            .filter(|e| e.state == "unknown")
            .all(|e| e.title == "???" && e.summary.is_empty())
    );
    assert!(
        zh.entries
            .iter()
            .filter(|e| e.state == "unknown")
            .all(|e| e.title == "？？？" && e.summary.is_empty())
    );
    Ok(())
}

#[test]
fn rc17_5c_08_inventory_marks_equipped_manuals_and_slotted_talismans_controlled() -> TestRes {
    let gd = shared_gd()?;
    let (session, mut db) = load_y200()?;
    let pid = session
        .player_id
        .parse::<PersonId>()
        .map_err(|e| format!("parse player_id: {e}"))?;

    // Add a combat talisman & a Phù Bảo owned by p5267 and slot both.
    let tal_id = ItemId::from_u32(990001).ok_or("tal id")?;
    let pb_id = ItemId::from_u32(990002).ok_or("pb id")?;
    db.upsert_item(
        tal_id,
        ItemRecord {
            id: tal_id.to_string(),
            owner_id: Some(session.player_id.clone()),
            kind: Some("talisman".to_owned()),
            name: Some("Hỏa Đạn Phù".to_owned()),
            template: Some(json!("hoa_dan_phu")),
            tier: Some(0),
            qty: Some(3.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        pb_id,
        ItemRecord {
            id: pb_id.to_string(),
            owner_id: Some(session.player_id.clone()),
            kind: Some("phu_bao".to_owned()),
            name: Some("Huyền Kim Phù Bảo".to_owned()),
            is_phu_bao: Some(true),
            tier: Some(1),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = db.people.get_mut(pid) {
        p.slotted_talismans = Some(json!([
            { "slot": 0, "item_id": tal_id.to_string(), "template_id": "hoa_dan_phu" }
        ]));
        p.slotted_phu_bao = Some(json!({
            "item_id": pb_id.to_string(),
            "template_id": "phu_bao_t1"
        }));
    }

    let inv = build_inventory_with_graphs(
        InventoryQuery {
            filter: None,
            category: None,
            offset: 0,
            limit: 500,
        },
        &session,
        &db,
        Some(&gd),
        CompileGraphs::default(),
    );

    let manual = inv
        .items
        .iter()
        .find(|i| i.id == "i15804")
        .ok_or("missing i15804 in p5267 inventory")?;
    assert!(manual.equipped);
    assert_eq!(manual.equipped_slot.as_deref(), Some("manual"));
    assert!(manual.controlled);
    assert!(!manual.overflow);

    let tal = inv
        .items
        .iter()
        .find(|i| i.id == tal_id.to_string())
        .ok_or("missing slotted talisman")?;
    assert!(tal.equipped);
    assert_eq!(tal.equipped_slot.as_deref(), Some("talisman"));
    assert!(tal.controlled);
    assert!(!tal.overflow);

    let pb = inv
        .items
        .iter()
        .find(|i| i.id == pb_id.to_string())
        .ok_or("missing slotted phu_bao")?;
    assert!(pb.equipped);
    assert_eq!(pb.equipped_slot.as_deref(), Some("talisman"));
    assert!(pb.controlled);
    assert!(!pb.overflow);
    Ok(())
}

#[test]
fn rc17_5c_09_quests_and_event_modals_localize_via_tier2_l10n_overlays() -> TestRes {
    let gd = shared_gd()?;
    let (mut session, db) = load_y200()?;

    // 1. QuestsView: l51 Y200 quests localize dynamically in EN vs VI.
    let q_en = build_quests_state_for_locale(&session, &db, Some(&gd), "en");
    let q_vi = build_quests_state_for_locale(&session, &db, Some(&gd), "vi");
    let l51_en: Vec<_> = q_en
        .board_offers
        .iter()
        .filter(|o| o.board_id == "l51")
        .collect();
    let l51_vi: Vec<_> = q_vi
        .board_offers
        .iter()
        .filter(|o| o.board_id == "l51")
        .collect();
    assert_eq!(l51_en.len(), 3);
    assert_eq!(l51_vi.len(), 3);
    for (en_row, vi_row) in l51_en.iter().zip(l51_vi.iter()) {
        assert_ne!(
            en_row.title, vi_row.title,
            "EN quest offer '{}' should differ from raw VI '{}'",
            en_row.title, vi_row.title
        );
    }

    // Verify SimHost dispatch wires `&self.settings.locale` into `ViewReq::QuestsState`.
    let mut host = load_y200_host(Arc::clone(&gd))?;
    let host_en = match post_view(&mut host, ViewReq::QuestsState, "en")? {
        Reply::QuestsState(v) => v,
        other => return Err(format!("expected QuestsState, got {other:?}")),
    };
    let host_l51_en: Vec<&str> = host_en
        .board_offers
        .iter()
        .filter(|o| o.board_id == "l51")
        .map(|o| o.title.as_str())
        .collect();
    let direct_l51_en: Vec<&str> = l51_en.iter().map(|o| o.title.as_str()).collect();
    assert_eq!(host_l51_en, direct_l51_en);

    // 2. PendingModalView::Event: st_a7o_03_2 localizes in EN while preserving VI in VI.
    session.pending_event = json!({
        "template_id": "st_a7o_03_2",
        "source_domain": "events_stories",
        "title": "Ngõ Lò Muối Chặn Đường",
        "text": "Họ chặn ngõ sau lò muối.",
        "choices": [
            { "id": "c0", "orig_idx": 0, "label": "Đấu thẳng" },
            { "id": "c1", "orig_idx": 1, "label": "Lùi bước" }
        ]
    });
    let ev_en = build_pending_modal_with_locale(&session, &db, Some(&gd), "en");
    let ev_vi = build_pending_modal_with_locale(&session, &db, Some(&gd), "vi");
    match (ev_en.payload, ev_vi.payload) {
        (
            PendingModalPayload::Event {
                title: t_en,
                body_markup: b_en,
                choices: ch_en,
                ..
            },
            PendingModalPayload::Event { title: t_vi, .. },
        ) => {
            assert_eq!(t_en, "Waylaid by the Salt Kilns");
            assert_eq!(t_vi, "Ngõ Lò Muối Chặn Đường");
            assert_ne!(b_en, "Họ chặn ngõ sau lò muối.");
            assert!(!ch_en.is_empty());
            assert_ne!(ch_en[0].label, "Đấu thẳng");
        }
        other => return Err(format!("expected Event modal payloads, got {other:?}")),
    }
    Ok(())
}

#[test]
fn rc17_5c_10_tribulation_view_no_raw_tam_ma_and_gates_talisman_preview_on_pill() -> TestRes {
    let gd = shared_gd()?;
    let (session, mut db, pid) = make_player_world()?;

    let base_view = build_tribulation_detail(&session, &db, Some(&gd));
    assert!(
        base_view.prep_notes.iter().all(|n| !n.contains("tam_ma")),
        "prep_notes must not leak raw tam_ma slug: {:?}",
        base_view.prep_notes
    );
    assert!(
        base_view.prep_notes.iter().any(|n| n.contains("Tâm Ma")),
        "prep_notes should show proper Tâm Ma spelling"
    );

    // Give the player 2 Phá Cảnh Phù and 0 breakthrough pills.
    let tal_id = ItemId::from_u32(770001).ok_or("tal")?;
    db.upsert_item(
        tal_id,
        ItemRecord {
            id: tal_id.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("talisman".to_owned()),
            template: Some(json!("pha_canh")),
            qty: Some(2.0),
            ..ItemRecord::default()
        },
    );
    let with_tal_no_pill = build_tribulation_detail(&session, &db, Some(&gd));
    assert_eq!(with_tal_no_pill.pha_canh_count, 2);
    assert!(
        (with_tal_no_pill.survival_estimate - base_view.survival_estimate).abs() < 1e-9,
        "Phá Cảnh Phù without a breakthrough pill must not inflate survival_estimate ({} vs {})",
        with_tal_no_pill.survival_estimate,
        base_view.survival_estimate
    );
    Ok(())
}

#[test]
fn rc17_5c_11_workshop_kiln_fee_includes_dan_lo_fee_and_forge_gp_quote() -> TestRes {
    let gd = shared_gd()?;
    let (session, mut db, pid) = make_player_world()?;
    db.ledger.set_player_id_raw(Some(pid));
    db.ledger
        .mint(&Holder::Player, 5_000.0, &MoneyCause::Mine)
        .map_err(|e| format!("mint: {e}"))?;

    // Sect `s1` holds `l1` with a completed `dan_lo` Master Kiln charging `fee = 20` to outsiders.
    let sid = SectId::from_u32(1).ok_or("s1")?;
    db.upsert_sect(
        sid,
        SectRecord {
            id: sid.to_string(),
            name: "Đan Đỉnh Tông".to_owned(),
            ..SectRecord::default()
        },
    );
    let lid = PlaceId::from_u32(1).ok_or("l1")?;
    if let Some(pl) = db.places.get_mut(lid) {
        pl.sect_id = Some(sid.to_string());
    }
    if let Some(p) = db.people.get_mut(pid) {
        let mut skills = OrdMap::new();
        skills.insert(
            "dan_dao".to_owned(),
            SkillEntryRecord {
                level: 6,
                ..SkillEntryRecord::default()
            },
        );
        let refine_skill = gd
            .crafting_refining
            .config
            .get("skill")
            .and_then(DataVal::as_str)
            .unwrap_or("luyen_khi");
        skills.insert(
            refine_skill.to_owned(),
            SkillEntryRecord {
                level: 4,
                ..SkillEntryRecord::default()
            },
        );
        p.skills = Some(skills);
    }

    let mut extras: OrdMap<String, Value> = OrdMap::new();
    extras.insert("use_fee".to_owned(), json!(20));
    extras.insert("public_use".to_owned(), json!(true));
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            kind: "dan_lo".to_owned(),
            founder_sect_id: Some(sid.to_string()),
            stage: 3,
            refinement: 0,
            damaged_stage: 0,
            standing_state: "intact".to_owned(),
            work_phase: "idle".to_owned(),
            work_mode: "build".to_owned(),
            extras,
            ..GreatProjectRecord::default()
        },
    );

    let view =
        build_refining_detail_with_graphs(&session, &db, Some(&gd), CompileGraphs::default());
    let expected_fee = sim_world::provinces::compute_gp_use_fee(
        &db,
        Some(&gd),
        db.great_projects.get("l1").ok_or("gp l1")?,
        pid,
    );
    assert!(
        expected_fee > 0,
        "test setup must yield positive dan_lo fee, got {expected_fee}"
    );
    // Breakthrough pill Alchemy recipe (0 base fuel) MUST include `fee_lt` on `kiln_fee_lt`.
    let bt_rec = view
        .recipes
        .iter()
        .find(|r| {
            r.category == "alchemy"
                && r.known
                && gd
                    .items_recipes
                    .recipes
                    .get_by_key(&r.recipe_id)
                    .is_some_and(|def| {
                        def.effect.get("type").and_then(DataVal::as_str) == Some("breakthrough")
                    })
        })
        .ok_or("missing known breakthrough pill recipe in workshop")?;
    assert!(
        bt_rec.kiln_fee_lt >= expected_fee as f64,
        "Alchemy breakthrough pill kiln_fee_lt must include dan_lo fee ({expected_fee}), got {}",
        bt_rec.kiln_fee_lt
    );

    // Forge recipe kiln_fee_lt must match `recipe_quote_gd(gd, &req).1.total_lt` (fuel + gp_fee).
    let forge_rec = view
        .recipes
        .iter()
        .find(|r| r.category == "forge")
        .ok_or("missing forge recipe")?;
    let base_val = gd
        .items_artifacts
        .bases
        .iter()
        .find(|b| b.get("id").and_then(DataVal::as_str) == Some(forge_rec.recipe_id.as_str()))
        .and_then(|b| {
            b.get("base_value")
                .or_else(|| b.get("value"))
                .and_then(DataVal::as_f64)
        })
        .unwrap_or(100.0);
    let perk = gd
        .great_projects
        .kinds
        .get_by_key("dan_lo")
        .and_then(|kd| kd.perk.as_map());
    let fuel_floor = perk
        .and_then(|p| p.get("fuel_floor").and_then(DataVal::as_f64))
        .unwrap_or(0.70)
        .clamp(0.1, 1.0);
    let fuel_c = perk
        .and_then(|p| p.get("fuel_c").and_then(DataVal::as_f64))
        .unwrap_or(0.25)
        .max(0.0);
    let fuel_mult_gp = (fuel_floor + (1.0 - fuel_floor) / (1.0 + fuel_c)).clamp(fuel_floor, 1.0);
    let unbound_m = perk
        .and_then(|p| p.get("unbound_fuel_cut_m").and_then(DataVal::as_f64))
        .unwrap_or(0.12);
    let unbound_c = perk
        .and_then(|p| p.get("unbound_fuel_cut_c").and_then(DataVal::as_f64))
        .unwrap_or(0.5);
    let unbound_raw = unbound_m * unbound_c / (1.0 + unbound_c);
    let heat_m = perk
        .and_then(|p| p.get("grade_heat_m").and_then(DataVal::as_f64))
        .unwrap_or(0.08);
    let heat_c = perk
        .and_then(|p| p.get("grade_heat_c").and_then(DataVal::as_f64))
        .unwrap_or(0.5);
    let heat_bonus = heat_m * heat_c / (1.0 + heat_c);
    let person = db.people.get(pid).ok_or("person")?;
    let lc = sim_rules::character::linh_can::LinhCan::from_person(person);
    let hoa_p = lc.purity("hoa");
    let kim_p = lc.purity("kim");
    let expected_req = RefineRequest {
        op: OP_CUSTOM.to_owned(),
        base_id: forge_rec.recipe_id.clone(),
        base_value: base_val,
        tier: 0,
        grade: 0,
        skill_level: 4,
        hoa_purity: hoa_p,
        kim_purity: kim_p,
        ngo_tinh: 50.0,
        purse_lt: 5_000,
        gp_active: true,
        gp_fee: expected_fee,
        gp_fuel_mult: fuel_mult_gp,
        gp_grade_heat_bonus: heat_bonus,
        gp_unbound_raw_bonus: unbound_raw,
        tier_value_scales: tier_value_scales_from_gd(&gd),
        grade_power_mults: grade_power_mults_from_gd(&gd),
        ..RefineRequest::default()
    };
    let (_, q) = recipe_quote_gd(&gd, &expected_req);
    assert!(q.use_gp_kiln && q.gp_fee == expected_fee);
    assert!(
        (forge_rec.kiln_fee_lt - q.total_lt as f64).abs() < 1e-6,
        "Forge kiln_fee_lt ({}) should match recipe_quote_gd total_lt ({}) for {}",
        forge_rec.kiln_fee_lt,
        q.total_lt,
        forge_rec.recipe_id
    );

    // Named Forge recipe also includes `gp_fee` + `gp_fuel_mult` via `recipe_quote_gd`.
    let named_rec = view
        .recipes
        .iter()
        .find(|r| r.category == "named_forge")
        .ok_or("missing named_forge recipe")?;
    let ni = gd
        .named_items
        .get_by_key(&named_rec.recipe_id)
        .ok_or("named item def")?;
    let n_base_val = gd
        .items_artifacts
        .bases
        .iter()
        .find(|b| b.get("id").and_then(DataVal::as_str) == Some(ni.base.as_str()))
        .and_then(|b| {
            b.get("base_value")
                .or_else(|| b.get("value"))
                .and_then(DataVal::as_f64)
        })
        .unwrap_or(100.0);
    let n_req = RefineRequest {
        op: OP_NAMED.to_owned(),
        base_id: ni.base.clone(),
        base_value: n_base_val,
        tier: (named_rec.tier.saturating_sub(1)) as usize,
        grade: ni.grade.min(4) as usize,
        skill_level: 4,
        hoa_purity: hoa_p,
        kim_purity: kim_p,
        ngo_tinh: 50.0,
        purse_lt: 5_000,
        gp_active: true,
        gp_fee: expected_fee,
        gp_fuel_mult: fuel_mult_gp,
        gp_unbound_raw_bonus: unbound_raw,
        tier_value_scales: tier_value_scales_from_gd(&gd),
        grade_power_mults: grade_power_mults_from_gd(&gd),
        ..RefineRequest::default()
    };
    let (_, nq) = recipe_quote_gd(&gd, &n_req);
    assert!(
        (named_rec.kiln_fee_lt - nq.total_lt as f64).abs() < 1e-6,
        "Named Forge kiln_fee_lt ({}) should match recipe_quote_gd total_lt ({})",
        named_rec.kiln_fee_lt,
        nq.total_lt
    );
    Ok(())
}

#[test]
fn rc17_5c_12_dao_helpers_ignores_empty_item_element() -> TestRes {
    let gd = shared_gd()?;
    let (_, mut db, pid) = make_player_world()?;
    let iid = ItemId::from_u32(880001).ok_or("item")?;
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("artifact".to_owned()),
            base: Some("sword".to_owned()),
            element: Some(String::new()),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = db.people.get_mut(pid) {
        let mut slots = OrdMap::new();
        slots.insert("weapon".to_owned(), iid.to_string());
        p.equip_slots = Some(slots);
    }
    let person = db.people.get(pid).ok_or("person")?;
    let sig = build_signals_from_person(person, &db, Some(&gd), None);
    assert!(
        !sig.elems.contains_key(""),
        "build_signals_from_person must ignore empty string item element"
    );
    Ok(())
}
