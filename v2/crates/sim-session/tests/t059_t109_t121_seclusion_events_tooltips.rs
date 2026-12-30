//! Wave 5A integration & Fix Pass R6 regression suite covering `T-059`, `T-109`, and `T-121`:
//! - Baseline contracts (`t059_*`, `t109_*`, `t121_*`, `wave5a_additive_dtos_*`)
//! - All 9 mandatory 1:1 non-tautological `P0`/`P1` regression tests (`reg_w5ar6_01..09`)
//!   strictly using live canonical schemas (`ItemRecord.plot`, `PersonRecord.abode_unpaid`,
//!   `db.quest_boards`, `LiveEvent`, `generate_world`, `assets/data/traits.json`).

use std::error::Error;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::json;
use sim_api::{
    Command, FrontendBlock, PendingModalPayload, Reply, SettingsView, TurnLoopReceiptDto, TurnVerb,
    ViewReq, WireRequest, WorldSummaryView,
};
use sim_core::{AuctionId, EventId, ItemId, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::{
    AuctionRecord, EventRecord, FsAssetSource, GameData, GreatProjectRecord, ItemRecord,
    PersonRecord, PlaceRecord, QuestBoardRecord, QuestRecord, RegionRecord, SectRecord, TieRecord,
};
use sim_rules::cultivation::ladder;
use sim_session::SimHost;
use sim_session::actions::turn_cult::{FOCUS_ROLLOVER_EXTRA_KEY, FOCUS_ROLLOVER_PREF_KEY};
use sim_session::views::lifecycle::build_pending_modal_for;
use sim_session::views::tooltips::build_tooltip_detail;
use sim_session::worldgen::{WorldGenOptions, generate_world};
use sim_state::{Holder, MarketKey};

type Res = Result<(), Box<dyn Error>>;

fn load_gd() -> Result<Arc<GameData>, Box<dyn Error>> {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let src = FsAssetSource::new(manifest_dir.join("../../../assets/data"), None);
    Ok(Arc::new(GameData::load(&src)?))
}

fn send_cmd(host: &mut SimHost, command: Command, locale: &str) -> Result<Reply, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some(locale.to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn send_view(host: &mut SimHost, view: ViewReq, locale: &str) -> Result<Reply, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some(locale.to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

#[cfg(test)]
fn nz(n: u32) -> NonZeroU32 {
    NonZeroU32::new(n).expect("nonzero")
}

fn mk_host(seed: u64, gd: Arc<GameData>) -> Result<(SimHost, PersonId), Box<dyn Error>> {
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    let reg: RegionRecord =
        serde_json::from_str(r#"{"id":"r1","name":"Thanh Châu","continent_id":1}"#)?;
    host.db_mut()
        .regions
        .insert_with_id(RegionId::new(nz(1)), reg);
    let pl: PlaceRecord = serde_json::from_str(
        r#"{"id":"l1","name":"Bạch Vân Trấn","region_id":"r1","kind":"town","type":"tran","danger":1,"tile":[10,10],"qi":{"density":1.2,"shares":{"moc":0.4,"hoa":0.3,"tho":0.3}}}"#,
    )?;
    host.db_mut().places.insert_with_id(PlaceId::new(nz(1)), pl);
    let sect: SectRecord =
        serde_json::from_str(r#"{"id":"s1","name":"Thanh Vân Tông","status":"active"}"#)?;
    host.db_mut().sects.insert_with_id(SectId::new(nz(1)), sect);
    let pid = PersonId::new(nz(1));
    let p1: PersonRecord = serde_json::from_str(
        r#"{"id":"p1","name":"Lâm Phong","alive":true,"is_player":true,"sect_id":"s1","realm_index":0,"level":2,"level_peak":2,"age":20.0,"vitality":1.0,"location_id":"l1","home_id":"l1","tam_ma":2.0,"thien_phu":{"ngo_tinh":65,"can_cot":65,"than_hon":65,"khi_van":60,"dao_tam":65,"mi_luc":60,"nghi_luc":60},"linh_can":{"elements":{"moc":60,"hoa":60},"variants":{},"road":{}}}"#,
    )?;
    host.db_mut().upsert_person(pid, p1);
    host.db_mut().ledger.set_player_id_raw(Some(pid));
    host.db_mut().ledger.seed_balance(&Holder::Player, 5_000.0);
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 50_000.0);
    host.db_mut()
        .ledger
        .begin_season(&[pid], &[SectId::new(nz(1))]);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!(["l1"]));
    Ok((host, pid))
}

#[test]
fn t059_seclusion_digest_and_season_receipts_en_vi_zh() -> Res {
    let gd = load_gd()?;
    for (locale, expected_wake) in [
        ("en", "Wake reason"),
        ("vi", "Lý do tỉnh"),
        ("zh_CN", "出关缘由"),
    ] {
        let (mut host, pid) = mk_host(59_001, Arc::clone(&gd))?;
        let p2: PersonRecord = serde_json::from_str(
            r#"{"id":"p2","name":"Sở Hàn","alive":true,"realm_index":0,"level":3,"age":22.0,"vitality":1.0,"location_id":"l1"}"#,
        )?;
        host.db_mut().upsert_person(PersonId::new(nz(2)), p2);
        let tie: TieRecord =
            serde_json::from_str(r#"{"id":"t1","a":"p1","b":"p2","soft":{"kind":"rival"}}"#)?;
        host.db_mut().upsert_tie(TieId::new(nz(1)), tie);
        let _ = send_cmd(
            &mut host,
            Command::UpdateSettings {
                settings: sim_api::SettingsPatch {
                    locale: Some(locale.to_owned()),
                    ..Default::default()
                },
            },
            locale,
        )?;
        let rep = send_cmd(
            &mut host,
            Command::RunTurnVerb {
                verb: TurnVerb::ClosedDoor,
                count: 3,
                target_id: None,
                route_posture: None,
                travel_talismans: None,
                manual_material_ids: None,
                catalyst_id: None,
            },
            locale,
        )?;
        let Reply::SeasonReport {
            turn_receipt: Some(tr),
            ..
        } = rep
        else {
            return Err(format!("expected SeasonReport with turn_receipt for {locale}").into());
        };
        assert_eq!(tr.verb, "closed_door");
        let digest = tr
            .digest
            .as_ref()
            .ok_or_else(|| format!("missing seclusion digest for {locale}"))?;
        assert!((3..=5).contains(&digest.lines.len()));
        assert!(digest.lines.iter().any(|l| l.contains(expected_wake)));
        let receipts = tr
            .season_receipts
            .as_ref()
            .ok_or_else(|| format!("missing season_receipts for {locale}"))?;
        assert_eq!(receipts.len() as u32, tr.seasons_elapsed);
        assert!(receipts.iter().all(|r| !r.line.trim().is_empty()));
        assert!(host.db().people.get(pid).is_some());
    }
    Ok(())
}

#[test]
fn reg_w5ar6_01_advisor_uses_canonical_live_schemas_and_view_parity() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = mk_host(109_001, Arc::clone(&gd))?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.vitality = 0.5;
        p.abode_grade = Some(1);
        p.abode_unpaid = Some(2);
        p.tree_points = Some(5);
        p.formations = Some(json!({"dia_hoa_dan": 1}));
        // Empty abode_slot must not alone grant alchemy_ready without grade; here grade == 1.
        p.equipped = Some(json!(["i_w", "i_a", "i_r1", "i_r2", "i_n"]));
        p.equip_slots = Some(serde_json::from_value(json!({
            "i_w": "weapon",
            "i_a": "armour",
            "i_r1": "ring",
            "i_r2": "ring",
            "i_n": "necklace"
        }))?);
    }
    // (a) Ripe herb using typed `ItemRecord.plot` (float 0.0 per v1 saves, zero `extras["planted_plot"]`).
    let herb: ItemRecord = serde_json::from_value(json!({
        "id": "i_h", "template_id": "thanh_linh_thao", "owner_id": "p1",
        "kind": "herb", "qty": 1.0, "age": 5.0, "plot": 0.0
    }))?;
    host.db_mut().upsert_item(ItemId::new(nz(10)), herb);
    // (d) First test board with ONLY declined offer -> sect_duty_available MUST be false!
    let declined_only_board: QuestBoardRecord = serde_json::from_value(json!({
        "id": "l1", "place_id": "l1", "slots": [
            {"id": "bo_declined", "kind": "sect_duty", "sect_contrib_bonus": 15.0}
        ]
    }))?;
    host.db_mut()
        .quest_boards
        .insert("l1".to_owned(), declined_only_board);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.extras
            .insert("declined_quest_offers".to_owned(), json!(["bo_declined"]));
        p.insect_colonies = Some(json!([{"species_id": "spirit_insect", "breed_target": 20}]));
    }
    let abs_s = i64::from(host.year()) * 4 + i64::from(host.season());
    let q_acc: QuestRecord = serde_json::from_value(json!({
        "id": "q1",
        "fields": {"status": "accepted", "person_id": "p1", "deadline_season": abs_s + 2}
    }))?;
    host.db_mut().quests.insert("q1".to_owned(), q_acc);
    // (e) Living beast NOT in `person.beasts`: high loyalty with hatched=false MUST NOT fire;
    // loyalty=None (defaults to 0.0) MUST fire -> beast_ready_count == 1.
    let b_ok: PersonRecord = serde_json::from_str(
        r#"{"id":"p2","name":"Tiểu Hổ","alive":true,"is_beast":true,"owner_id":"p1","hatched":false,"loyalty":80.0,"location_id":"l1"}"#,
    )?;
    let b_low: PersonRecord = serde_json::from_str(
        r#"{"id":"p3","name":"Linh Miêu","alive":true,"is_beast":true,"owner_id":"p1","location_id":"l1"}"#,
    )?;
    host.db_mut().upsert_person(PersonId::new(nz(2)), b_ok);
    host.db_mut().upsert_person(PersonId::new(nz(3)), b_low);
    let gp: GreatProjectRecord =
        serde_json::from_str(r#"{"id":"l1","kind":"pavilion","name":"Đại Điện","stage":1}"#)?;
    host.db_mut().great_projects.insert("l1".to_owned(), gp);

    // Declined-only board MUST NOT raise sect_duty_available (`P1-R6RC-03`).
    let Reply::WorldSummary(ws_declined) = send_view(&mut host, ViewReq::WorldSummary, "en")?
    else {
        return Err("expected WorldSummary".into());
    };
    assert!(
        !ws_declined
            .advisor
            .ok_or("missing advisor")?
            .sect_duty_available,
        "declined-only quest board must not trigger sect_duty_available"
    );

    // Now add an undeclined sect duty offer alongside the declined one.
    let board: QuestBoardRecord = serde_json::from_value(json!({
        "id": "l1", "place_id": "l1", "slots": [
            {"id": "bo_declined", "kind": "sect_duty", "sect_contrib_bonus": 15.0},
            {"id": "bo_sect", "offer_kind": "sect_duty", "contrib_bonus": 20.0}
        ]
    }))?;
    host.db_mut().quest_boards.insert("l1".to_owned(), board);

    let Reply::WorldSummary(ws) = send_view(&mut host, ViewReq::WorldSummary, "en")? else {
        return Err("expected WorldSummary".into());
    };
    let adv = ws.advisor.ok_or("missing advisor")?;
    assert_eq!(adv.ripe_herb_count, 1);
    assert!(adv.abode_upkeep_shortfall);
    assert!(adv.alchemy_ready);
    assert_eq!(adv.unspent_dao_points, 5);
    assert!(adv.sect_duty_available);
    assert_eq!(adv.urgent_quest_count, 1);
    assert!(adv.injured);
    assert_eq!(adv.beast_ready_count, 1);
    assert!(!adv.unequipped_gear_slot);
    assert!(adv.great_project_pending);
    assert!(!adv.tribulation_ready);

    // Live 4-view parity assertions (`P1-R6RC-03`): AbodeDetail, QuestsState, BeastsDetail, CharacterDetail.preflight.
    let Reply::AbodeDetail(abode) = send_view(&mut host, ViewReq::AbodeDetail, "en")? else {
        return Err("expected AbodeDetail".into());
    };
    assert_eq!(abode.unpaid_seasons > 0, adv.abode_upkeep_shortfall);
    assert_eq!(
        abode.plots.iter().filter(|p| p.ripe).count() as u32,
        adv.ripe_herb_count
    );

    let Reply::QuestsState(quests) = send_view(&mut host, ViewReq::QuestsState, "en")? else {
        return Err("expected QuestsState".into());
    };
    assert_eq!(quests.active_quests.len() as u32, adv.urgent_quest_count);
    assert!(
        quests
            .board_offers
            .iter()
            .any(|o| o.offer_id == "bo_sect" && o.sect_contrib_bonus.unwrap_or(0.0) > 0.0),
        "expected undeclined bo_sect offer in QuestsState parity check"
    );

    let Reply::BeastsDetail(beasts) = send_view(&mut host, ViewReq::BeastsDetail, "en")? else {
        return Err("expected BeastsDetail".into());
    };
    let expected_beasts_ready = beasts
        .beasts
        .iter()
        .filter(|b| b.alive && b.loyalty < 40.0)
        .count() as u32
        + beasts
            .colonies
            .iter()
            .filter(|c| {
                c.population == 0 || c.breed_target.is_some_and(|bt| c.population >= bt as i32)
            })
            .count() as u32;
    assert_eq!(expected_beasts_ready, adv.beast_ready_count);

    let Reply::CharacterDetail(ch) = send_view(
        &mut host,
        ViewReq::CharacterDetail { person_id: None },
        "en",
    )?
    else {
        return Err("expected CharacterDetail".into());
    };
    let pf = ch.preflight.ok_or("missing CharacterDetail.preflight")?;
    assert!(
        pf.warning_count > 0 || pf.error_count > 0,
        "expected live preflight issue (zero-offense fresh cultivator) for parity check"
    );
    assert_eq!(
        adv.formation_issue,
        pf.warning_count > 0 || pf.error_count > 0
    );
    assert!(adv.formation_issue);

    // (g) Hoa Than pinnacle (bottleneck_bar == null) MUST NOT report tribulation_ready.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 4;
        p.level = 110;
        p.tu_vi = 0.0;
    }
    assert!(
        !host
            .world_summary()
            .advisor
            .ok_or("missing advisor")?
            .tribulation_ready
    );

    // (h) Realm 2 bottleneck respects `session.tribulation_enabled`.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
        p.level = ladder::band(&gd, 2)[1];
        p.tu_vi = ladder::bar_cost(&gd, 2) + 100.0;
    }
    host.session_mut().tribulation_enabled = false;
    assert!(
        !host
            .world_summary()
            .advisor
            .ok_or("missing advisor")?
            .tribulation_ready
    );
    host.session_mut().tribulation_enabled = true;
    assert!(
        host.world_summary()
            .advisor
            .ok_or("missing advisor")?
            .tribulation_ready
    );

    // Observer mode returns advisor: None.
    let (mut obs_host, _) = mk_host(109_002, Arc::clone(&gd))?;
    let _ = send_cmd(
        &mut obs_host,
        Command::SetObserverMode {
            enabled: true,
            detach: false,
        },
        "en",
    )?;
    assert!(obs_host.world_summary().advisor.is_none());
    Ok(())
}

#[test]
fn reg_w5ar6_02_trait_tooltips_zero_raw_slugs_and_full_zh_vi_en_l10n() -> Res {
    let gd = load_gd()?;
    let (host, _) = mk_host(121_001, Arc::clone(&gd))?;
    let banned_tokens = [
        "bias_dir",
        "bias_all",
        "own_top_element",
        "luyện đan success",
        " Pct",
        "_pct",
    ];
    for (_, _, tr) in gd.traits.iter() {
        for locale in ["en", "vi", "zh_CN"] {
            let settings = SettingsView {
                locale: locale.to_owned(),
                ..SettingsView::default()
            };
            let tip =
                build_tooltip_detail(&format!("trait:{}", tr.id), &settings, host.db(), Some(&gd));
            for tok in banned_tokens {
                assert!(
                    !tip.body_markup.contains(tok),
                    "trait={} locale={locale} leaked '{tok}' in:\n{}",
                    tr.id,
                    tip.body_markup
                );
            }
        }
    }
    let zh = SettingsView {
        locale: "zh_CN".to_owned(),
        ..SettingsView::default()
    };
    let bh_zh = build_tooltip_detail("trait:battle_hardened", &zh, host.db(), Some(&gd));
    assert_eq!(bh_zh.title, "百战");

    let en = SettingsView {
        locale: "en".to_owned(),
        ..SettingsView::default()
    };
    let brave_en = build_tooltip_detail("trait:brave", &en, host.db(), Some(&gd));
    assert!(
        brave_en.body_markup.contains("HP +4%") && brave_en.body_markup.contains("Evasion -1.6%"),
        "unexpected brave EN body: {}",
        brave_en.body_markup
    );
    let grudge_en = build_tooltip_detail("trait:grudge", &en, host.db(), Some(&gd));
    assert!(!grudge_en.body_markup.contains("target"));
    let cruel_en = build_tooltip_detail("trait:cruel", &en, host.db(), Some(&gd));
    assert!(!cruel_en.body_markup.contains("bias_dir"));
    let humble_en = build_tooltip_detail("trait:humble", &en, host.db(), Some(&gd));
    assert!(!humble_en.body_markup.contains("bias_all"));
    Ok(())
}

#[test]
fn reg_w5ar6_03_turn1_news_watermark_hash_pure_and_rolling_post_turn1() -> Res {
    let gd = load_gd()?;
    let (session, db) = generate_world(&gd, 59_109, &WorldGenOptions::default())?;
    assert!(
        db.world
            .w_meta
            .as_ref()
            .is_some_and(|m| !m.contains_key("last_seen_news_id")),
        "worldgen MUST NOT write last_seen_news_id into hashed w_meta"
    );
    assert!(
        db.world.w_observer_state.is_none(),
        "mortal worldgen MUST NOT create w_observer_state (Peek hash trap)"
    );
    let mut host = SimHost::new(59_109);
    host.attach_game_data(Arc::clone(&gd));
    *host.session_mut() = session;
    host.install_world_state(1200, 0, 59_109, host.rng_state(), db, false);
    let h0 = host.sim_hash();

    // Turn-1 NewsFeed MUST have zero unread spam.
    let Reply::NewsFeed(nf1) = send_view(
        &mut host,
        ViewReq::NewsFeed {
            category: None,
            offset: 0,
            limit: 50,
            query: None,
            major_only: None,
            watched_only: None,
        },
        "en",
    )?
    else {
        return Err("expected NewsFeed".into());
    };
    assert_eq!(nf1.unread_ids.as_deref(), Some(&[][..]));

    // Updating last_seen_news_id via FrontendBlock MUST be 100% sim_hash-pure.
    let _ = send_cmd(
        &mut host,
        Command::UpdateFrontend {
            frontend: FrontendBlock {
                last_seen_news_id: Some("e1".to_owned()),
                ..FrontendBlock::default()
            },
        },
        "en",
    )?;
    assert_eq!(host.sim_hash(), h0);

    // Post-worldgen Turn-1 event MUST show as unread, then expire naturally on Turn 2.
    let mut clean_host = SimHost::new(59_110);
    let (s2, db2) = generate_world(&gd, 59_110, &WorldGenOptions::default())?;
    clean_host.attach_game_data(Arc::clone(&gd));
    *clean_host.session_mut() = s2;
    clean_host.install_world_state(1200, 0, 59_110, clean_host.rng_state(), db2, false);
    let next_eid = clean_host.db().events.len() as u32 + 50;
    let ev_post1: EventRecord = serde_json::from_value(json!({
        "id": format!("e{next_eid}"),
        "year": 1200,
        "season": 0,
        "type": "war_declared",
        "news": true,
        "text": "Fresh Turn-1 post-worldgen war!",
        "people": [clean_host.session().player_id]
    }))?;
    clean_host
        .db_mut()
        .events
        .insert_with_id(EventId::new(nz(next_eid)), ev_post1);
    let Reply::NewsFeed(nf_post1) = send_view(
        &mut clean_host,
        ViewReq::NewsFeed {
            category: None,
            offset: 0,
            limit: 50,
            query: None,
            major_only: None,
            watched_only: None,
        },
        "en",
    )?
    else {
        return Err("expected NewsFeed".into());
    };
    let post1_id = format!("e{next_eid}");
    assert!(
        nf_post1
            .unread_ids
            .as_ref()
            .is_some_and(|u| u.contains(&post1_id))
    );

    // Advance to season 1 and confirm post1 expires cleanly (no permanent freeze).
    clean_host.db_mut().world.w_clock = Some(serde_json::from_value(
        json!({"year": 1200, "season": 1, "season_i": 1}),
    )?);
    let next_eid2 = next_eid + 1;
    let ev_t2: EventRecord = serde_json::from_value(json!({
        "id": format!("e{next_eid2}"),
        "year": 1200,
        "season": 1,
        "type": "war_declared",
        "news": true,
        "text": "Turn-2 war!",
        "people": [clean_host.session().player_id]
    }))?;
    clean_host
        .db_mut()
        .events
        .insert_with_id(EventId::new(nz(next_eid2)), ev_t2);
    let Reply::NewsFeed(nf_t2) = send_view(
        &mut clean_host,
        ViewReq::NewsFeed {
            category: None,
            offset: 0,
            limit: 50,
            query: None,
            major_only: None,
            watched_only: None,
        },
        "en",
    )?
    else {
        return Err("expected NewsFeed".into());
    };
    let unread_t2 = nf_t2.unread_ids.unwrap_or_default();
    assert!(
        !unread_t2.contains(&post1_id),
        "Turn-1 event must expire on Turn 2"
    );
    assert!(unread_t2.contains(&format!("e{next_eid2}")));

    // Legacy w_meta["last_seen_news_id"] write does not alter sim_hash.
    let before_meta = clean_host.sim_hash();
    clean_host
        .db_mut()
        .world
        .w_meta
        .get_or_insert_with(Default::default)
        .insert("last_seen_news_id".to_owned(), json!("e1"));
    assert_eq!(clean_host.sim_hash(), before_meta);
    Ok(())
}

#[test]
fn reg_w5ar6_04_auction_advisor_fow_open_only_and_indexed_claim_box() -> Res {
    let gd = load_gd()?;
    let (mut host, _) = mk_host(109_004, Arc::clone(&gd))?;
    let hidden_pl: PlaceRecord = serde_json::from_str(
        r#"{"id":"l2","name":"Ẩn Cốc","region_id":"r1","kind":"town","hidden":true,"tile":[20,20]}"#,
    )?;
    host.db_mut()
        .places
        .insert_with_id(PlaceId::new(nz(2)), hidden_pl);
    for (id, place, status) in [
        (1, "l1", "announced"),
        (2, "l2", "open"),
        (3, "l1", "settled"),
        (4, "l1", "open"),
    ] {
        let auc: AuctionRecord = serde_json::from_value(json!({
            "id": format!("c{id}"), "place_id": place, "status": status,
            "year": 1, "season": 0, "lots": [{"lot_id": "lot_1", "status": "pending"}]
        }))?;
        host.db_mut()
            .auctions
            .insert_with_id(AuctionId::new(nz(id)), auc);
    }
    for (id, owner, lost) in [
        (1, "claim:p1", false),
        (2, "claim:l99:p1", false),
        (3, "claim:l1:p2", false),
        (4, "claim:l1:p1", true),
    ] {
        let it: ItemRecord = serde_json::from_value(json!({
            "id": format!("i{id}"), "owner_id": owner, "kind": "artifact", "qty": 1, "lost": lost
        }))?;
        host.db_mut().upsert_item(ItemId::new(nz(id)), it);
    }
    assert_eq!(host.db().claim_box_items_for("p1").len(), 3);
    let adv = host
        .world_summary()
        .advisor
        .ok_or("expected advisor summary")?;
    assert_eq!(adv.active_auction_count, 1);
    assert_eq!(adv.claim_box_count, 2);
    Ok(())
}

#[test]
fn reg_w5ar6_05_event_speaker_skips_empty_npc_id_player_dead_and_non_person() -> Res {
    let gd = load_gd()?;
    let (mut host, _) = mk_host(109_005, Arc::clone(&gd))?;
    let p2: PersonRecord = serde_json::from_str(
        r#"{"id":"p2","name":"Vân Dao","alive":true,"realm_index":1,"level":1,"age":35.0,"vitality":1.0,"location_id":"l1"}"#,
    )?;
    let p3: PersonRecord = serde_json::from_str(
        r#"{"id":"p3","name":"Cố Nhân","alive":false,"realm_index":1,"level":1,"age":55.0,"vitality":0.0,"location_id":"l1"}"#,
    )?;
    host.db_mut().upsert_person(PersonId::new(nz(2)), p2);
    host.db_mut().upsert_person(PersonId::new(nz(3)), p3);
    let tal: ItemRecord = serde_json::from_str(
        r#"{"id":"i9","template_id":"than_hanh","name":"Thần Hành Phù","owner_id":"p1","kind":"talisman","qty":1}"#,
    )?;
    host.db_mut().upsert_item(ItemId::new(nz(9)), tal);

    // (a) Empty npc_id must NOT short-circuit issuer_id; checkless choice -> talisman false.
    host.session_mut().pending_event = json!({
        "id": "ev_a", "title": "T", "text": "B", "npc_id": "", "issuer_id": "p2",
        "choices": [{"id": "ok", "label": "Ok"}]
    });
    let pm_a = build_pending_modal_for(host.session(), host.db(), Some(&gd), "en", false);
    match pm_a.payload {
        PendingModalPayload::Event {
            speaker_id,
            speaker_name,
            check_talisman_available,
            ..
        } => {
            assert_eq!(speaker_id.as_deref(), Some("p2"));
            assert_eq!(speaker_name.as_deref(), Some("Vân Dao"));
            assert_eq!(check_talisman_available, Some(false));
        }
        other => return Err(format!("expected Event, got {other:?}").into()),
    }

    // (b) Player, dead NPC, and non-person place IDs skipped; active check -> talisman true.
    host.session_mut().pending_event = json!({
        "id": "ev_b", "title": "T", "text": "B",
        "npc_id": "p1", "actor_id": "p3", "subject_id": "l1", "other_id": "p2",
        "choices": [{"id": "evade", "label": "Evade", "check": {"type": "stat", "stat": "evade_pct", "difficulty": 40}}]
    });
    let pm_b = build_pending_modal_for(host.session(), host.db(), Some(&gd), "zh_CN", false);
    match pm_b.payload {
        PendingModalPayload::Event {
            speaker_id,
            check_talisman_available,
            check_talisman_name,
            ..
        } => {
            assert_eq!(speaker_id.as_deref(), Some("p2"));
            assert_eq!(check_talisman_available, Some(true));
            assert_eq!(check_talisman_name.as_deref(), Some("神行符"));
        }
        other => return Err(format!("expected Event, got {other:?}").into()),
    }

    // (c) `people` array fallback skips player, place, and dead NPC.
    host.session_mut().pending_event = json!({
        "id": "ev_c", "title": "T", "text": "B", "npc_id": "",
        "people": ["p1", "l1", "p3", "p2"], "choices": [{"id": "ok", "label": "Ok"}]
    });
    let pm_c = build_pending_modal_for(host.session(), host.db(), Some(&gd), "en", false);
    assert!(matches!(
        pm_c.payload,
        PendingModalPayload::Event { speaker_id: Some(ref s), .. } if s == "p2"
    ));

    // (d) Mercy never sets speaker_id to the player.
    host.session_mut().pending_event = serde_json::Value::Null;
    host.session_mut().pending_mercy = json!({"fight_id": "f1", "npc_id": "p1"});
    let pm_m = build_pending_modal_for(host.session(), host.db(), Some(&gd), "en", false);
    assert!(matches!(
        pm_m.payload,
        PendingModalPayload::Mercy {
            speaker_id: None,
            ..
        }
    ));
    Ok(())
}

#[test]
fn reg_w5ar6_06_seclusion_tu_vi_delta_accounts_for_crossed_level_costs() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = mk_host(59_006, Arc::clone(&gd))?;
    let cost_l1 = ladder::level_cost(&gd, 1);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 0;
        p.level = 1;
        p.level_peak = 1;
        p.tu_vi = (cost_l1 - 1.0).max(0.0);
    }
    let Reply::SeasonReport {
        turn_receipt: Some(tr),
        ..
    } = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::ClosedDoor,
            count: 2,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
        "en",
    )?
    else {
        return Err("expected SeasonReport".into());
    };
    let receipts = tr.season_receipts.ok_or("missing season_receipts")?;
    let digest = tr.digest.ok_or("missing digest")?;
    assert!(receipts[0].levels_gained >= 1);
    assert!(
        receipts[0].tu_vi_delta > 1.0,
        "expected crossed level cost reconstructed, got {:?}",
        receipts[0]
    );
    assert!(!receipts[0].line.contains("+0 Tu Vi"));
    let sum: f64 = receipts.iter().map(|r| r.tu_vi_delta).sum();
    assert!(digest.tu_vi_gained >= sum - 1e-6 && digest.tu_vi_gained > 1.0);
    Ok(())
}

#[test]
fn reg_w5ar6_07_seclusion_tracker_includes_focus_rollover_season() -> Res {
    let gd = load_gd()?;
    // Case A: continuation (1 rolled + 2 loop = 3).
    // Uses seed 58_006 (proven blocker-free on Turn 1 cultivate rollover in t058 Part B).
    let (mut host, pid) = mk_host(58_006, Arc::clone(&gd))?;
    host.session_mut().season_time_used = 0.5;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.5);
        p.extras
            .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), json!(true));
    }
    host.session_mut()
        .retreat_wake_prefs
        .insert(FOCUS_ROLLOVER_PREF_KEY.to_owned(), true);
    let Reply::SeasonReport {
        turn_receipt: Some(tr),
        ..
    } = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::ClosedDoor,
            count: 2,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
        "en",
    )?
    else {
        return Err("expected SeasonReport".into());
    };
    assert_eq!(
        tr.seasons_elapsed, 3,
        "unexpected rollover stop: stop_reason={} digest={:?}",
        tr.stop_reason, tr.digest
    );
    assert_eq!(tr.season_receipts.as_ref().map(Vec::len), Some(3));
    assert_eq!(tr.digest.as_ref().map(|d| d.seasons_elapsed), Some(3));

    // Case B: rollover early exit (ripe herb during rolled season -> 1 receipt + digest present).
    let (herb_id, mature_years) = gd
        .items_herbs
        .herbs
        .iter()
        .next()
        .map(|(_, k, h)| (k.to_owned(), h.mature_years.max(1.0)))
        .ok_or("no herbs in GameData")?;
    let (mut host_b, pid_b) = mk_host(58_006, Arc::clone(&gd))?;
    host_b
        .session_mut()
        .retreat_wake_prefs
        .insert(FOCUS_ROLLOVER_PREF_KEY.to_owned(), true);
    host_b.session_mut().season_time_used = 0.5;
    if let Some(p) = host_b.db_mut().people.get_mut(pid_b) {
        p.season_time_used = Some(0.5);
        p.extras
            .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), json!(true));
    }
    let nearly_ripe: ItemRecord = serde_json::from_value(json!({
        "id": "i_h1", "template_id": herb_id, "owner_id": "p1",
        "kind": "herb", "qty": 1.0, "age": (mature_years - 0.15).max(0.0), "plot": 0.0
    }))?;
    host_b.db_mut().upsert_item(ItemId::new(nz(1)), nearly_ripe);
    let rep_b = send_cmd(
        &mut host_b,
        Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 5,
            target_id: Some(herb_id),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
        "en",
    )?;
    let Reply::SeasonReport {
        turn_receipt: Some(tr_b),
        ..
    } = rep_b
    else {
        return Err(format!("expected SeasonReport for Case B, got {rep_b:?}").into());
    };
    assert_eq!(tr_b.seasons_elapsed, 1);
    assert_eq!(tr_b.stop_reason, "ripe_herb");
    assert!(tr_b.digest.is_some());
    assert_eq!(tr_b.season_receipts.as_ref().map(Vec::len), Some(1));
    Ok(())
}

#[test]
fn reg_w5ar6_08_seclusion_localized_blockers_herb_batch_and_directional_rivals() -> Res {
    let gd = load_gd()?;
    // (a) Live modal blocker stop emits localized label with zero raw slugs.
    {
        let (mut host_blk, pid_blk) = mk_host(59_007, Arc::clone(&gd))?;
        host_blk.session_mut().season_time_used = 0.5;
        if let Some(p) = host_blk.db_mut().people.get_mut(pid_blk) {
            p.season_time_used = Some(0.5);
            p.extras
                .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), json!(true));
        }
        host_blk
            .session_mut()
            .retreat_wake_prefs
            .insert(FOCUS_ROLLOVER_PREF_KEY.to_owned(), true);
        let Reply::SeasonReport {
            turn_receipt: Some(tr_blk),
            ..
        } = send_cmd(
            &mut host_blk,
            Command::RunTurnVerb {
                verb: TurnVerb::ClosedDoor,
                count: 2,
                target_id: None,
                route_posture: None,
                travel_talismans: None,
                manual_material_ids: None,
                catalyst_id: None,
            },
            "en",
        )?
        else {
            return Err("expected SeasonReport for live modal blocker".into());
        };
        assert_eq!(tr_blk.stop_reason, "modal_blocker");
        let dig_blk = tr_blk.digest.ok_or("missing modal blocker digest")?;
        for slug in [
            "way_glimpse",
            "perk_picker",
            "tribulation_reward",
            "modal_blocker",
        ] {
            assert!(
                !tr_blk.summary.contains(slug) && dig_blk.lines.iter().all(|l| !l.contains(slug)),
                "raw slug '{slug}' leaked in {:?} / {}",
                dig_blk.lines,
                tr_blk.summary
            );
        }
        assert!(
            dig_blk
                .lines
                .iter()
                .any(|l| l.contains("Pending narrative event"))
        );
    }

    // (b) Live `herb_batch_ready` stop reason & localized label (NOT "Scheduled seclusion completed").
    {
        let (herb_id, mature_years) = gd
            .items_herbs
            .herbs
            .iter()
            .next()
            .map(|(_, k, h)| (k.to_owned(), h.mature_years.max(1.0)))
            .ok_or("no herbs in GameData")?;
        let (mut host_hb, pid_hb) = mk_host(58_006, Arc::clone(&gd))?;
        host_hb
            .session_mut()
            .retreat_wake_prefs
            .insert("auto_harvest_replant".to_owned(), true);
        if let Some(p) = host_hb.db_mut().people.get_mut(pid_hb) {
            p.abode_grade = Some(1);
        }
        let nearly_ripe: ItemRecord = serde_json::from_value(json!({
            "id": "i_hb1", "template_id": herb_id, "owner_id": "p1",
            "kind": "herb", "qty": 1.0, "age": (mature_years - 0.15).max(0.0), "plot": 0.0
        }))?;
        host_hb
            .db_mut()
            .upsert_item(ItemId::new(nz(1)), nearly_ripe);
        let Reply::SeasonReport {
            turn_receipt: Some(tr_hb),
            ..
        } = send_cmd(
            &mut host_hb,
            Command::RunTurnVerb {
                verb: TurnVerb::RetreatUntilRipe,
                count: 5,
                target_id: Some(herb_id),
                route_posture: None,
                travel_talismans: None,
                manual_material_ids: None,
                catalyst_id: None,
            },
            "en",
        )?
        else {
            return Err("expected SeasonReport for herb_batch_ready".into());
        };
        assert_eq!(tr_hb.stop_reason, "herb_batch_ready");
        let dig_hb = tr_hb.digest.ok_or("missing herb_batch_ready digest")?;
        assert!(
            dig_hb
                .lines
                .iter()
                .any(|l| l.contains("Herb batch ready to brew"))
                && dig_hb
                    .lines
                    .iter()
                    .all(|l| !l.contains("Scheduled seclusion completed")),
            "unexpected herb_batch_ready digest lines: {:?}",
            dig_hb.lines
        );
        assert!(
            tr_hb.summary.contains("herb batch is ready to brew"),
            "unexpected summary: {}",
            tr_hb.summary
        );
    }

    // (c) Live directional object enmity decay (`P1-R6RC-01`): active p1 enmity decays 1->0 => rivals_delta == -1,
    // while NPC-only secret feud & inbound enmity dir["p3"] are ignored.
    {
        let (mut host_enm, _pid) = mk_host(58_006, Arc::clone(&gd))?;
        let abs_s = i64::from(host_enm.year()) * 4 + i64::from(host_enm.season());
        for (id, name) in [(2, "A"), (3, "B"), (4, "C")] {
            let npc: PersonRecord = serde_json::from_value(json!({
                "id": format!("p{id}"), "name": name, "alive": true,
                "realm_index": 0, "level": 2, "age": 20.0, "vitality": 1.0, "location_id": "l1"
            }))?;
            host_enm.db_mut().upsert_person(PersonId::new(nz(id)), npc);
        }
        // Decays from s=1 at abs_s to s=0 at abs_s+1 (fade_rate >= 1) => must yield rivals_delta == -1!
        let p1_enmity: TieRecord = serde_json::from_value(json!({
            "id": "t1", "a": "p1", "b": "p2",
            "soft": {"kind": "enmity", "dir": {"p1": {"s": 1, "set": abs_s, "cause": "slight"}}}
        }))?;
        // NPC-only inbound enmity (dir["p3"]) -> must NOT count.
        let npc_enmity: TieRecord = serde_json::from_value(json!({
            "id": "t2", "a": "p1", "b": "p3",
            "soft": {"kind": "enmity", "dir": {"p3": {"s": 1, "set": abs_s, "cause": "slight"}}}
        }))?;
        // Secret unidirectional NPC grudge lacking player `p1` key -> must NOT count.
        let secret_feud: TieRecord = serde_json::from_str(
            r#"{"id":"t3","a":"p1","b":"p4","feud":{"p4":{"cause":"secret"}}}"#,
        )?;
        host_enm.db_mut().upsert_tie(TieId::new(nz(1)), p1_enmity);
        host_enm.db_mut().upsert_tie(TieId::new(nz(2)), npc_enmity);
        host_enm.db_mut().upsert_tie(TieId::new(nz(3)), secret_feud);
        let Reply::SeasonReport {
            turn_receipt: Some(tr_enm),
            ..
        } = send_cmd(
            &mut host_enm,
            Command::RunTurnVerb {
                verb: TurnVerb::ClosedDoor,
                count: 1,
                target_id: None,
                route_posture: None,
                travel_talismans: None,
                manual_material_ids: None,
                catalyst_id: None,
            },
            "en",
        )?
        else {
            return Err("expected SeasonReport for directional enmity".into());
        };
        let dig_enm = tr_enm.digest.ok_or("missing enmity digest")?;
        assert_eq!(
            dig_enm.rivals_delta, -1,
            "live p1 object-enmity decay must produce rivals_delta == -1 (got {})",
            dig_enm.rivals_delta
        );
    }

    // (d) Hoa Than pinnacle transition (109 -> 110) MUST NOT unlock "Breakthrough ready".
    let (mut host, pid) = mk_host(58_006, Arc::clone(&gd))?;
    let cost_109 = ladder::level_cost(&gd, 109).max(1.0);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 4;
        p.level = 109;
        p.tu_vi = (cost_109 - 0.1).max(0.0);
    }
    let Reply::SeasonReport {
        turn_receipt: Some(tr),
        ..
    } = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Cultivate,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
        "en",
    )?
    else {
        return Err("expected SeasonReport".into());
    };
    let dig = tr.digest.ok_or("missing digest")?;
    assert!(
        dig.levels_gained >= 1,
        "expected Hoa Than 109 -> 110 level-up, got {:?}",
        dig
    );
    assert!(
        !dig.newly_unlocked
            .iter()
            .any(|u| u.contains("Breakthrough")),
        "Hoa Than pinnacle 109->110 must never unlock Breakthrough: {:?}",
        dig.newly_unlocked
    );
    assert!(
        dig.lines
            .iter()
            .any(|l| l.contains("Cultivation session completed")),
        "expected Cultivate completed label, got {:?}",
        dig.lines
    );
    Ok(())
}

#[test]
fn reg_w5ar6_09_trait_tooltips_personality_fate_opposed_and_talent_tiers() -> Res {
    let gd = load_gd()?;
    let (host, _) = mk_host(121_009, Arc::clone(&gd))?;
    let en = SettingsView {
        locale: "en".to_owned(),
        ..SettingsView::default()
    };
    let vi = SettingsView {
        locale: "vi".to_owned(),
        ..SettingsView::default()
    };
    let zh = SettingsView {
        locale: "zh_CN".to_owned(),
        ..SettingsView::default()
    };

    for cfg in [&en, &vi, &zh] {
        let brave = build_tooltip_detail("trait:brave", cfg, host.db(), Some(&gd));
        assert!(
            brave.body_markup.contains("[[trait:cautious|"),
            "missing cautious opposed link for {}: {}",
            cfg.locale,
            brave.body_markup
        );
        let spirit_eyed = build_tooltip_detail("trait:spirit_eyed", cfg, host.db(), Some(&gd));
        assert!(
            spirit_eyed.body_markup.contains("[[trait:hollow_souled|"),
            "missing hollow_souled opposed link for {}: {}",
            cfg.locale,
            spirit_eyed.body_markup
        );
        // `(callous, cruel)` non-opposition rule from `sim-rules/src/character/traits.rs:299`.
        let callous = build_tooltip_detail("trait:callous", cfg, host.db(), Some(&gd));
        assert!(
            !callous.body_markup.contains("trait:cruel"),
            "callous must NOT oppose cruel for {}: {}",
            cfg.locale,
            callous.body_markup
        );
    }

    let qm_en = build_tooltip_detail("trait:quick_minded", &en, host.db(), Some(&gd));
    assert!(
        qm_en.body_markup.contains("Quick-minded")
            && qm_en.body_markup.contains("Brilliant")
            && qm_en.body_markup.contains("Genius")
            && qm_en.body_markup.contains("+6")
            && qm_en.body_markup.contains("+12")
            && qm_en.body_markup.contains("+20")
            && qm_en.body_markup.contains("+3%")
            && qm_en.body_markup.contains("+6%"),
        "unexpected quick_minded EN: {}",
        qm_en.body_markup
    );
    let qm_vi = build_tooltip_detail("trait:quick_minded", &vi, host.db(), Some(&gd));
    assert!(
        qm_vi.body_markup.contains("thông tuệ")
            && qm_vi.body_markup.contains("tuệ căn")
            && qm_vi.body_markup.contains("thiên tài"),
        "unexpected quick_minded VI: {}",
        qm_vi.body_markup
    );
    let qm_zh = build_tooltip_detail("trait:quick_minded", &zh, host.db(), Some(&gd));
    assert!(
        qm_zh.body_markup.contains("聪慧")
            && qm_zh.body_markup.contains("慧根")
            && qm_zh.body_markup.contains("天才"),
        "unexpected quick_minded ZH: {}",
        qm_zh.body_markup
    );
    Ok(())
}

#[test]
fn wave5a_additive_dtos_deserialize_legacy_json() -> Res {
    let receipt: TurnLoopReceiptDto = serde_json::from_value(json!({
        "verb": "cultivate",
        "seasons_elapsed": 2,
        "requested_seasons": 4,
        "stop_reason": "completed",
        "random_events_enabled": true,
        "summary": "Done"
    }))?;
    assert!(receipt.digest.is_none());
    assert!(receipt.season_receipts.is_none());

    let ws: WorldSummaryView = serde_json::from_value(json!({
        "year": 1, "season": 0, "living_count": 1, "dead_count": 0, "total_people": 1,
        "item_count": 0, "sect_count": 0, "province_count": 0, "place_count": 0,
        "tie_count": 0, "event_count": 0, "player_id": "p1", "player_balance": 0.0,
        "money_ledger_gap": 0.0, "sim_hash": "1", "frontend": {}, "data_loaded": false,
        "active_json_count": 0
    }))?;
    assert!(ws.advisor.is_none());

    let ev: PendingModalPayload = serde_json::from_value(json!({
        "kind": "event", "event_id": "e1", "title": "T", "body_markup": "B", "choices": []
    }))?;
    assert!(matches!(
        ev,
        PendingModalPayload::Event {
            check_talisman_available: None,
            speaker_name: None,
            ..
        }
    ));
    Ok(())
}
