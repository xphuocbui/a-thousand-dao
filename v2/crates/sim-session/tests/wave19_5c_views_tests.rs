//! Wave 19 Sub-Lane `5C` (`sim-session` Views) regression tests (`RC19-5C-01..07`).
//!
//! Covers contracts `IC-W19-DANLO`, `IC-W19-MARKET-STOCK`, `IC-W19-NEWS-CATEGORY`,
//! `IC-W19-CONG-PHAP-EMPTY`, `IC-W19-ITEM-TEMPLATE-ID`, and ADR-0007 view-time localization.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, PendingModalPayload, Reply, WireRequest};
use sim_core::{EventId, ItemId, PersonId};
use sim_data::{EventRecord, FsAssetSource, GameData, ItemRecord};
use sim_session::SimHost;
use sim_session::views::character::{
    InventoryQuery, build_character_detail, build_inventory_with_graphs,
};
use sim_session::views::craft_abode::build_refining_detail_with_graphs;
use sim_session::views::fight::fight_compile::CompileGraphs;
use sim_session::views::lifecycle::{
    build_pending_modal_with_locale, build_tribulation_detail_localized,
};
use sim_session::views::observer_god::build_world_legends_for;
use sim_session::views::story::{build_news_feed_for_data, localized_event_text_with_gd};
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

fn post_cmd(host: &mut SimHost, command: Command, locale: &str) -> Result<Reply, String> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some(locale.to_owned()),
    })
    .map_err(|e| format!("encode cmd: {e}"))?;
    serde_json::from_slice(&host.post(&req)).map_err(|e| format!("decode cmd: {e}"))
}

#[test]
fn rc19_5c_01_stage1_dan_lo_quotes_exact_f5_kiln_fee_matching_actions() -> TestRes {
    let gd = shared_gd()?;
    let (session, mut db) = load_y200()?;
    let pid: PersonId = "p5267".parse().map_err(|e| format!("pid: {e}"))?;

    // Fund purse well above fuel + 30 LT outsider F5 fee.
    let _ = db.ledger.mint(
        &Holder::Player,
        2_000.0,
        &MoneyCause::Custom("test_fund".to_owned()),
    );

    // Baseline at plain market town l51 (no dan_lo GP).
    if let Some(p) = db.people.get_mut(pid) {
        p.location_id = Some("l51".to_owned());
    }
    let plain =
        build_refining_detail_with_graphs(&session, &db, Some(&gd), CompileGraphs::default());

    // Move to l12 (standing Stage-1 dan_lo held by s14 openness=2 -> +30 LT outsider fee).
    if let Some(p) = db.people.get_mut(pid) {
        p.location_id = Some("l12".to_owned());
    }
    let expected_f5_fee = {
        let gp = db.great_projects.get("l12").ok_or("missing l12 dan_lo")?;
        assert_eq!(gp.kind, "dan_lo");
        assert_eq!(gp.stage, 1);
        assert!(!sim_world::provinces::is_gp_complete_active(gp));
        sim_world::provinces::compute_gp_use_fee(&db, Some(&gd), gp, pid)
    };
    assert_eq!(
        expected_f5_fee, 30,
        "y200 l12 Stage-1 dan_lo F5 outsider fee for Realm 0 must be 30 LT"
    );

    let at_l12 =
        build_refining_detail_with_graphs(&session, &db, Some(&gd), CompileGraphs::default());

    // Both Alchemy (paid non-breakthrough pills) and Forge recipes must quote exact
    // 1.0x base fuel + 30 LT F5 fee (no Stage-3 fuel discount on Stage 1).
    let plain_alch = plain
        .recipes
        .iter()
        .find(|r| r.category == "alchemy" && r.kiln_fee_lt > 0.0)
        .ok_or("missing paid alchemy recipe")?;
    let l12_alch = at_l12
        .recipes
        .iter()
        .find(|r| r.category == "alchemy" && r.recipe_id == plain_alch.recipe_id)
        .ok_or("missing matching alchemy recipe at l12")?;
    assert!(
        (l12_alch.kiln_fee_lt - (plain_alch.kiln_fee_lt + expected_f5_fee as f64)).abs() < 1e-6,
        "alchemy quote mismatch at Stage-1 dan_lo: got {} expected {} + {}",
        l12_alch.kiln_fee_lt,
        plain_alch.kiln_fee_lt,
        expected_f5_fee
    );
    assert!(
        l12_alch.success_rate >= plain_alch.success_rate,
        "Stage-1 dan_lo must retain seat craft_divider_pts boost"
    );

    let plain_forge = plain
        .recipes
        .iter()
        .find(|r| r.category == "forge" && r.kiln_fee_lt > 0.0)
        .ok_or("missing forge recipe")?;
    let l12_forge = at_l12
        .recipes
        .iter()
        .find(|r| r.category == "forge" && r.recipe_id == plain_forge.recipe_id)
        .ok_or("missing matching forge recipe at l12")?;
    assert!(
        (l12_forge.kiln_fee_lt - (plain_forge.kiln_fee_lt + expected_f5_fee as f64)).abs() < 1e-6,
        "forge quote mismatch at Stage-1 dan_lo: got {} expected {} + {}",
        l12_forge.kiln_fee_lt,
        plain_forge.kiln_fee_lt,
        expected_f5_fee
    );

    // Low-purse fallback: when purse < fuel + fee, view falls back to use_gp_kiln = false (0 fee).
    let bal = db.ledger.balance(&Holder::Player);
    let _ = db.ledger.burn(
        &Holder::Player,
        bal,
        &MoneyCause::Custom("test_reset".to_owned()),
    );
    let _ = db.ledger.mint(
        &Holder::Player,
        plain_alch.kiln_fee_lt,
        &MoneyCause::Custom("test_low".to_owned()),
    );
    let low_purse =
        build_refining_detail_with_graphs(&session, &db, Some(&gd), CompileGraphs::default());
    let low_alch = low_purse
        .recipes
        .iter()
        .find(|r| r.category == "alchemy" && r.recipe_id == plain_alch.recipe_id)
        .ok_or("missing low-purse alchemy recipe")?;
    assert!(
        (low_alch.kiln_fee_lt - plain_alch.kiln_fee_lt).abs() < 1e-6,
        "low-purse fallback must omit F5 fee: got {} expected {}",
        low_alch.kiln_fee_lt,
        plain_alch.kiln_fee_lt
    );
    Ok(())
}

#[test]
fn rc19_5c_02_market_view_crafted_stock_matches_market_ops_on_y200_l51() -> TestRes {
    let gd = shared_gd()?;
    sim_world::economy::init_economy_from_gd(&gd);
    let mut host = load_y200_host(gd.clone())?;

    let mv =
        build_market_detail_for_locale(Some("l51"), host.session(), host.db(), Some(&gd), "en");
    assert_eq!(mv.market_id, "mk:s3");

    let mk = host
        .db()
        .markets
        .get("mk:s3")
        .ok_or("missing mk:s3 market")?;
    let crafted = mk
        .fields
        .get("crafted")
        .and_then(Value::as_object)
        .ok_or("missing mk:s3 crafted bucket")?;

    // Every surfaced crafted row must match `market_ops::live_entry_stock("crafted", obj)` 1:1.
    for cid in [
        "artifact2",
        "talisman1",
        "talisman2",
        "talisman3",
        "talisman4",
    ] {
        let obj = crafted
            .get(cid)
            .and_then(Value::as_object)
            .ok_or_else(|| format!("missing crafted entry {cid} in mk:s3"))?;
        let expected_stock = sim_world::economy::market_ops::live_entry_stock("crafted", obj);
        let row = mv
            .prices
            .iter()
            .find(|p| p.good_id == cid)
            .ok_or_else(|| format!("missing {cid} in MarketView.prices"))?;
        assert!(
            (row.stock - expected_stock).abs() < 1e-6,
            "{cid} stock mismatch: view={} live_entry_stock={}",
            row.stock,
            expected_stock
        );
        assert!(
            row.stock > 0.0,
            "{cid} must have positive live stock on y200 l51 (stock={})",
            row.stock
        );
        let expected_qty = (expected_stock / row.base_value_lt.max(1e-9))
            .floor()
            .max(0.0) as u32;
        assert_eq!(
            row.max_buy_qty, expected_qty,
            "{cid} max_buy_qty must equal floor(live_entry_stock / base_value_lt)"
        );
    }

    let art2 = mv
        .prices
        .iter()
        .find(|p| p.good_id == "artifact2")
        .ok_or("missing artifact2 row")?;
    assert!(
        art2.stock > 50.0 && art2.max_buy_qty >= 2,
        "artifact2 at y200 l51 must have stock > 50 and max_buy_qty >= 2, got stock={} qty={}",
        art2.stock,
        art2.max_buy_qty
    );
    let tal1 = mv
        .prices
        .iter()
        .find(|p| p.good_id == "talisman1")
        .ok_or("missing talisman1 row")?;
    assert!(
        tal1.max_buy_qty >= 3,
        "talisman1 at y200 l51 must have max_buy_qty >= 3, got {}",
        tal1.max_buy_qty
    );

    // Fund player and verify `MarketTrade` buy succeeds for `art2.max_buy_qty`.
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        10_000.0,
        &MoneyCause::Custom("test_fund".to_owned()),
    );
    let reply = post_cmd(
        &mut host,
        Command::MarketTrade {
            market_id: "mk:s3".to_owned(),
            good_id: "artifact2".to_owned(),
            side: "buy".to_owned(),
            qty: art2.max_buy_qty,
        },
        "en",
    )?;
    match reply {
        Reply::ActionAck {
            action, message, ..
        } => {
            assert!(
                !action.is_empty(),
                "buying artifact2 qty={} must succeed, got message: {message}",
                art2.max_buy_qty
            );
        }
        other => return Err(format!("expected ActionAck for MarketTrade, got {other:?}")),
    }
    Ok(())
}

#[test]
fn rc19_5c_03_news_view_normalizes_story_template_id_category_and_personal_filter() -> TestRes {
    let mut db = WorldDb::default();
    let e1 = EventId::from_u32(1).ok_or("e1")?;
    let e2 = EventId::from_u32(2).ok_or("e2")?;
    let e3 = EventId::from_u32(3).ok_or("e3")?;

    db.events.insert(
        e1,
        EventRecord {
            id: "e1".to_owned(),
            year: 1202,
            season: 0,
            event_type: Some("story".to_owned()),
            kind: Some("st_a7o_03_4".to_owned()),
            text: "A mysterious lantern lit the road.".to_owned(),
            ..EventRecord::default()
        },
    );
    db.events.insert(
        e2,
        EventRecord {
            id: "e2".to_owned(),
            year: 1202,
            season: 1,
            event_type: None,
            kind: Some("ev_a7h_201".to_owned()),
            text: "An herb vendor offered a rare root.".to_owned(),
            ..EventRecord::default()
        },
    );
    db.events.insert(
        e3,
        EventRecord {
            id: "e3".to_owned(),
            year: 1202,
            season: 2,
            event_type: Some("sect_war".to_owned()),
            kind: Some("sect_war".to_owned()),
            text: "Two sects clashed at the border.".to_owned(),
            ..EventRecord::default()
        },
    );

    let all = build_news_feed_for_data(None, 0, 50, "en", Some("p1"), &db, None);
    let r1 = all.rows.iter().find(|r| r.id == "e1").ok_or("missing e1")?;
    let r2 = all.rows.iter().find(|r| r.id == "e2").ok_or("missing e2")?;
    let r3 = all.rows.iter().find(|r| r.id == "e3").ok_or("missing e3")?;
    assert_eq!(r1.category, "story");
    assert_eq!(r2.category, "story");
    assert_eq!(r3.category, "sect_war");

    // Both normalized story rows must match the `"personal"` tab filter.
    let personal = build_news_feed_for_data(Some("personal"), 0, 50, "en", Some("p1"), &db, None);
    assert!(personal.rows.iter().any(|r| r.id == "e1"));
    assert!(personal.rows.iter().any(|r| r.id == "e2"));
    assert!(!personal.rows.iter().any(|r| r.id == "e3"));
    Ok(())
}

#[test]
fn rc19_5c_04_news_view_en_localizes_sect_treaty_signed_and_sect_works_on_y200() -> TestRes {
    let gd = shared_gd()?;
    let host = load_y200_host(gd.clone())?;
    let hash_before = host.sim_hash();

    let feed_en = build_news_feed_for_data(None, 0, 500, "en", Some("p5267"), host.db(), Some(&gd));
    let feed_zh =
        build_news_feed_for_data(None, 0, 500, "zh_CN", Some("p5267"), host.db(), Some(&gd));
    let feed_vi = build_news_feed_for_data(None, 0, 500, "vi", Some("p5267"), host.db(), Some(&gd));

    // `T-084` / `RC-W4R2-10`: `history.sect_works` (`e2348` / `e2349` on y200, `news: None`)
    // are routine non-significant sect-works chatter and MUST be excluded from NewsView, while
    // retaining full EN/ZH/VI localization coverage via `localized_event_text_with_gd`.
    for (id, raw_id) in [("e2348", 2348_u32), ("e2349", 2349_u32)] {
        assert!(
            !feed_en.rows.iter().any(|r| r.id == id),
            "routine sect_works {id} must be filtered out of EN NewsView"
        );
        assert!(
            !feed_zh.rows.iter().any(|r| r.id == id),
            "routine sect_works {id} must be filtered out of ZH NewsView"
        );
        assert!(
            !feed_vi.rows.iter().any(|r| r.id == id),
            "routine sect_works {id} must be filtered out of VI NewsView"
        );
        let ev = host
            .db()
            .events
            .get(EventId::from_u32(raw_id).ok_or("sect_works eid")?)
            .ok_or_else(|| format!("missing {id} in y200 db.events"))?;
        let en_txt = localized_event_text_with_gd(ev, "en", Some(&gd));
        assert!(
            en_txt.contains("Spirit fields"),
            "{id} EN must localize work slug to 'Spirit fields', got: {en_txt}"
        );
        assert!(
            !en_txt.contains("Linh điền"),
            "{id} EN leaked raw VI 'Linh điền': {en_txt}"
        );

        let zh_txt = localized_event_text_with_gd(ev, "zh_CN", Some(&gd));
        assert!(
            zh_txt.contains("灵田"),
            "{id} ZH must localize work slug to '灵田', got: {zh_txt}"
        );

        let vi_txt = localized_event_text_with_gd(ev, "vi", Some(&gd));
        assert!(vi_txt.contains("Linh điền"));
    }

    // Check all `sect_treaty_signed` events on y200 (`e1212`..`e1240`) across pagination.
    let treaty_en = build_news_feed_for_data(
        Some("sects"),
        0,
        500,
        "en",
        Some("p5267"),
        host.db(),
        Some(&gd),
    );
    let mut found_treaties = 0_usize;
    for row in &treaty_en.rows {
        if row.category == "sect_treaty_signed" {
            found_treaties += 1;
            assert!(
                row.text_markup.contains("signed a pact"),
                "EN treaty {} must localize cleanly, got: {}",
                row.id,
                row.text_markup
            );
            assert!(
                !row.text_markup.contains("ký kết") && !row.text_markup.contains("hiệp ước"),
                "EN treaty {} leaked raw VI: {}",
                row.id,
                row.text_markup
            );
        }
    }
    assert!(
        found_treaties >= 9,
        "expected >= 9 sect_treaty_signed rows on y200, got {found_treaties}"
    );

    // ADR-0007 view-time purity: sim_hash must be completely untouched.
    assert_eq!(host.sim_hash(), hash_before);
    Ok(())
}

#[test]
fn rc19_5c_05_tribulation_view_and_modal_localize_steps_bosses_and_rewards_en_vi() -> TestRes {
    let gd = shared_gd()?;
    let mut host = load_y200_host(gd.clone())?;
    let pid: PersonId = "p5267".parse().map_err(|e| format!("pid: {e}"))?;

    // Realm 2 (Core Formation -> Nascent Soul) with revealed boss `tk_na_canh_loi_chuy`.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
        p.extras.insert(
            "last_tribulation_result".to_owned(),
            json!({
                "step_id": "ket_dan_to_nguyen_anh",
                "from_realm": 2,
                "boss_id": "tk_na_canh_loi_chuy",
            }),
        );
    }
    let hash_before = host.sim_hash();
    let saved_pending_trib = host.session().pending_tribulation_reward.clone();
    let saved_extras = host.db().people.get(pid).map(|p| p.extras.clone());

    let en_r2 = build_tribulation_detail_localized(host.session(), host.db(), Some(&gd), "en");
    let vi_r2 = build_tribulation_detail_localized(host.session(), host.db(), Some(&gd), "vi");
    let zh_r2 = build_tribulation_detail_localized(host.session(), host.db(), Some(&gd), "zh_CN");

    assert_eq!(en_r2.boss_name, "Keen-Metal Thunder Hammer");
    assert_eq!(vi_r2.boss_name, "Canh Kim Lôi Chùy");
    assert!(
        en_r2
            .prep_notes
            .iter()
            .any(|n| n.contains("Minor Nascent-Soul Tribulation")),
        "EN prep_notes missing localized step name: {:?}",
        en_r2.prep_notes
    );
    assert!(
        vi_r2
            .prep_notes
            .iter()
            .any(|n| n.contains("Nguyên Anh Tiểu Thiên Kiếp")),
        "VI prep_notes missing localized step name: {:?}",
        vi_r2.prep_notes
    );
    assert!(
        zh_r2.prep_notes.iter().any(|n| n.contains("元婴小天劫")),
        "ZH prep_notes missing localized step name: {:?}",
        zh_r2.prep_notes
    );

    let r_en = en_r2
        .rewards
        .iter()
        .find(|r| r.reward_id.contains("thien_cong_dao_tinh"))
        .ok_or("missing thien_cong_dao_tinh EN reward")?;
    assert_eq!(r_en.title, "Heavenly-Artisan Dao Crystal");
    assert!(
        r_en.summary.contains("Keen-Metal Thunder Hammer")
            && !r_en.summary.contains("Canh Kim Lôi Chùy"),
        "EN reward summary leaked raw VI boss name: {}",
        r_en.summary
    );

    let r_vi = vi_r2
        .rewards
        .iter()
        .find(|r| r.reward_id.contains("thien_cong_dao_tinh"))
        .ok_or("missing thien_cong_dao_tinh VI reward")?;
    assert_eq!(r_vi.title, "Thiên Công Đạo Tinh");
    assert!(
        r_vi.summary.contains("Canh Kim Lôi Chùy")
            && r_vi.summary.contains("phẩm chất")
            && !r_vi.summary.contains("rarity"),
        "VI reward summary leaked raw EN tokens: {}",
        r_vi.summary
    );

    // Realm-2 localized views are strictly read-only.
    assert_eq!(host.sim_hash(), hash_before);

    // Realm 4 Ascension step (unrevealed boss) must never leak VI step name into EN.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 4;
        p.extras.shift_remove("last_tribulation_result");
    }
    let en_r4 = build_tribulation_detail_localized(host.session(), host.db(), Some(&gd), "en");
    let vi_r4 = build_tribulation_detail_localized(host.session(), host.db(), Some(&gd), "vi");
    let zh_r4 = build_tribulation_detail_localized(host.session(), host.db(), Some(&gd), "zh_CN");
    assert_eq!(en_r4.boss_name, "Nine-Heavens Ascension Tribulation");
    assert_eq!(vi_r4.boss_name, "Cửu Thiên Phi Thăng Kiếp");
    assert_eq!(zh_r4.boss_name, "九天飞升劫");

    // Pending TribulationReward modal using saved JSON shape (no `boss_id` persisted in SessionState).
    host.session_mut().pending_tribulation_reward = json!({
        "step_id": "ket_dan_to_nguyen_anh",
        "choices": [{
            "reward_id": "treasure:thien_cong_dao_tinh:1:4",
            "kind": "treasure",
            "template": "thien_cong_dao_tinh",
            "qty": 1,
            "rarity": 4,
            "label": "Heavenly-Artisan Dao Crystal",
            "summary": "treasure x1 (rarity 4) from Canh Kim Lôi Chùy",
        }]
    });
    let modal_en = build_pending_modal_with_locale(host.session(), host.db(), Some(&gd), "en");
    let modal_vi = build_pending_modal_with_locale(host.session(), host.db(), Some(&gd), "vi");
    match modal_en.payload {
        PendingModalPayload::TribulationReward { rewards, .. } => {
            assert_eq!(rewards.len(), 1);
            assert_eq!(rewards[0].title, "Heavenly-Artisan Dao Crystal");
            assert!(rewards[0].summary.contains("Keen-Metal Thunder Hammer"));
            assert!(!rewards[0].summary.contains("Canh Kim Lôi Chùy"));
        }
        other => return Err(format!("expected TribulationReward EN, got {other:?}")),
    }
    match modal_vi.payload {
        PendingModalPayload::TribulationReward { rewards, .. } => {
            assert_eq!(rewards.len(), 1);
            assert_eq!(rewards[0].title, "Thiên Công Đạo Tinh");
            assert!(rewards[0].summary.contains("Canh Kim Lôi Chùy"));
            assert!(rewards[0].summary.contains("phẩm chất 4"));
        }
        other => return Err(format!("expected TribulationReward VI, got {other:?}")),
    }

    // ADR-0007 purity: restore test mutations exactly and verify views never mutated state.
    host.session_mut().pending_tribulation_reward = saved_pending_trib;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
        if let Some(orig_extras) = saved_extras {
            p.extras = orig_extras;
        }
    }
    assert_eq!(host.sim_hash(), hash_before);
    Ok(())
}

#[test]
fn rc19_5c_06_empty_cong_phap_slots_emit_empty_name() -> TestRes {
    let gd = shared_gd()?;
    let (session, db) = load_y200()?;
    let cv = build_character_detail(Some("p5267"), &session, &db, Some(&gd))
        .ok_or("missing p5267 CharacterView")?;
    let empty_slots: Vec<_> = cv
        .cong_phap
        .iter()
        .filter(|s| s.tech_id.is_none())
        .collect();
    assert!(
        !empty_slots.is_empty(),
        "p5267 on y200 should have unoccupied aux cong_phap slots"
    );
    for slot in empty_slots {
        assert_eq!(
            slot.name, "",
            "empty cong_phap slot '{}' must emit empty name, got '{}'",
            slot.slot, slot.name
        );
        assert_eq!(slot.layer, 0);
    }
    Ok(())
}

#[test]
fn rc19_5c_07_artifact_item_cards_emit_base_slug_without_affecting_legends_dedup() -> TestRes {
    let gd = shared_gd()?;
    let (session, mut db) = load_y200()?;

    // Add two distinct artifacts with template_id=None, template=None, base=Some(...) to player p5267.
    let id_spear = ItemId::from_u32(990_001).ok_or("id_spear")?;
    let id_sword_a = ItemId::from_u32(990_002).ok_or("id_sword_a")?;
    let id_sword_b = ItemId::from_u32(990_003).ok_or("id_sword_b")?;
    db.upsert_item(
        id_spear,
        ItemRecord {
            id: "i990001".to_owned(),
            name: Some("An Hồn Thương".to_owned()),
            kind: Some("artifact".to_owned()),
            owner_id: Some("p5267".to_owned()),
            base: Some("thuong".to_owned()),
            tier: Some(2),
            grade: Some(2),
            rarity: Some(4),
            value: Some(1200.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        id_sword_a,
        ItemRecord {
            id: "i990002".to_owned(),
            name: Some("Thanh Phong Kiếm".to_owned()),
            kind: Some("artifact".to_owned()),
            owner_id: Some("p5267".to_owned()),
            base: Some("phi_kiem".to_owned()),
            tier: Some(3),
            grade: Some(3),
            rarity: Some(5),
            unique: Some(true),
            value: Some(9_000.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        id_sword_b,
        ItemRecord {
            id: "i990003".to_owned(),
            name: Some("Tử Điện Kiếm".to_owned()),
            kind: Some("artifact".to_owned()),
            owner_id: Some("p5267".to_owned()),
            base: Some("phi_kiem".to_owned()),
            tier: Some(3),
            grade: Some(3),
            rarity: Some(5),
            unique: Some(true),
            value: Some(9_500.0),
            ..ItemRecord::default()
        },
    );

    // 1. InventoryView ItemCardDto.template_id emits `base` slug.
    let inv = build_inventory_with_graphs(
        InventoryQuery {
            filter: None,
            category: Some("artifact"),
            offset: 0,
            limit: 100,
        },
        &session,
        &db,
        Some(&gd),
        CompileGraphs::default(),
    );
    let spear_card = inv
        .items
        .iter()
        .find(|c| c.id == "i990001")
        .ok_or("missing spear card in InventoryView")?;
    assert_eq!(spear_card.template_id.as_deref(), Some("thuong"));
    let sword_card = inv
        .items
        .iter()
        .find(|c| c.id == "i990002")
        .ok_or("missing sword card in InventoryView")?;
    assert_eq!(sword_card.template_id.as_deref(), Some("phi_kiem"));

    // 2. RefiningDetailView RefiningItemDto.template_id emits `base` slug.
    let ref_v =
        build_refining_detail_with_graphs(&session, &db, Some(&gd), CompileGraphs::default());
    let ref_spear = ref_v
        .items
        .iter()
        .find(|i| i.item_id == "i990001")
        .ok_or("missing spear in RefiningDetailView")?;
    assert_eq!(ref_spear.template_id.as_deref(), Some("thuong"));

    // 3. World Legends relic deduplication MUST keep both distinct `phi_kiem` unique relics
    //    (proving `views/mod.rs::item_template_id` was NOT altered to return generic `it.base`).
    let mut legends_db = WorldDb::default();
    legends_db.upsert_item(
        id_sword_a,
        ItemRecord {
            id: "i990002".to_owned(),
            name: Some("Thanh Phong Kiếm".to_owned()),
            kind: Some("artifact".to_owned()),
            base: Some("phi_kiem".to_owned()),
            tier: Some(3),
            grade: Some(4),
            rarity: Some(5),
            unique: Some(true),
            ..ItemRecord::default()
        },
    );
    legends_db.upsert_item(
        id_sword_b,
        ItemRecord {
            id: "i990003".to_owned(),
            name: Some("Tử Điện Kiếm".to_owned()),
            kind: Some("artifact".to_owned()),
            base: Some("phi_kiem".to_owned()),
            tier: Some(3),
            grade: Some(4),
            rarity: Some(5),
            unique: Some(true),
            ..ItemRecord::default()
        },
    );
    let wl = build_world_legends_for(1202, "en", &legends_db, Some(&session), true);
    assert_eq!(
        wl.relics.len(),
        2,
        "World Legends relic dedup must not collapse distinct unique relics sharing base='phi_kiem': {:?}",
        wl.relics.iter().map(|r| &r.name).collect::<Vec<_>>()
    );
    assert!(
        wl.relics.iter().any(|r| r.name == "Thanh Phong Kiếm")
            && wl.relics.iter().any(|r| r.name == "Tử Điện Kiếm")
    );
    Ok(())
}
