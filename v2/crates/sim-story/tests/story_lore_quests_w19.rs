//! Wave 19 Lane `4A` (`sim-story`) regression suite (`RC19-4A-01` .. `RC19-4A-06`,
//! contracts `IC-W19-HIDDEN-LORE` and `IC-W19-MERCY-TOAST`, ADR-0007 `sim_hash` purity).

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, PersonId, PlaceId, ProvinceId, RegionId, SectId, TieId};
use sim_data::{
    AssetSource, EventFlagRecord, EventRecord, FsAssetSource, GameData, PersonRecord, PlaceRecord,
    ProvinceRecord, QuestBoardRecord, RegionRecord, SectRecord, TieRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::events::mercy_perk::{MercyChoice, apply_mercy_action};
use sim_story::events::stories::materialize_event;
use sim_story::events::{
    ChoiceOutcome, EventChoice, EventEngine, EventEngineConfig, LiveEvent, TemplateLibrary,
    live_event_to_pending_json, localize_live_event, localize_pending_event_json,
};
use sim_story::interaction::{InteractMeta, interact_npc_with_gd};
use sim_story::quests::{
    QuestAction, advance_quest_stage, deliver_quest, execute_quest_action, list_board,
    mark_quest_stage_progress, on_event_resolved, trigger_stage_event,
};
use sim_world::tick_ctx::TickCtx;

type Res<T = ()> = Result<T, String>;

trait Must<T> {
    fn must(self, msg: &str) -> Res<T>;
}

impl<T> Must<T> for Option<T> {
    fn must(self, msg: &str) -> Res<T> {
        self.ok_or_else(|| msg.to_owned())
    }
}

impl<T, E: std::fmt::Display> Must<T> for Result<T, E> {
    fn must(self, msg: &str) -> Res<T> {
        self.map_err(|e| format!("{msg}: {e}"))
    }
}

fn gd_and_lib() -> &'static (GameData, TemplateLibrary) {
    static CELL: OnceLock<(GameData, TemplateLibrary)> = OnceLock::new();
    CELL.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let gd = GameData::load(&FsAssetSource::new(dir, None)).unwrap_or_default();
        let lib = TemplateLibrary::from_game_data(&gd);
        (gd, lib)
    })
}

fn pid(n: u32) -> PersonId {
    PersonId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn plid(n: u32) -> PlaceId {
    PlaceId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn eid(n: u32) -> EventId {
    EventId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn sid(n: u32) -> SectId {
    SectId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn rid(n: u32) -> RegionId {
    RegionId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn load_y200_fixture_root() -> Res<Value> {
    let dir =
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../tests/sim-oracle-tests/fixtures");
    let raw = FsAssetSource::new(dir, None)
        .read_bytes("y200_prestate.json")
        .must("read y200_prestate.json")?;
    serde_json::from_slice(&raw).must("parse y200_prestate.json")
}

fn load_y200_event(root: &Value, id: &str) -> Res<EventRecord> {
    let val = root
        .get("db")
        .unwrap_or(root)
        .get("tables")
        .and_then(|t| t.get("events"))
        .and_then(|evs| evs.get(id))
        .cloned()
        .must(&format!("missing y200 event {id}"))?;
    serde_json::from_value(val).must(&format!("decode y200 event {id}"))
}

fn mk_person(n: u32, name: &str, realm: i64, place: &str, is_player: bool) -> PersonRecord {
    PersonRecord {
        id: format!("p{n}"),
        name: name.to_owned(),
        alive: true,
        is_player,
        gender: Some("male".to_owned()),
        age: 28.0,
        realm_index: realm,
        stage: 0,
        level: (realm * 10 + 1).max(1),
        vitality: 1.0,
        location_id: Some(place.to_owned()),
        attitude: Some(json!(45)),
        met_player: Some(!is_player),
        ..PersonRecord::default()
    }
}

fn make_base_world() -> WorldDb {
    let mut db = WorldDb::new();
    db.regions.insert_with_id(
        rid(13),
        RegionRecord {
            id: "r13".to_owned(),
            name: "Ngư Ca Xuyên".to_owned(),
            holder: Some(Value::String("s3".to_owned())),
            ..RegionRecord::default()
        },
    );
    db.provinces.insert_with_id(
        ProvinceId::new(std::num::NonZeroU32::MIN),
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Hạc Đinh Phủ".to_owned(),
            region_id: "r13".to_owned(),
            places: vec!["l51".to_owned(), "l4".to_owned()],
            ..ProvinceRecord::default()
        },
    );
    db.sects.insert_with_id(
        sid(3),
        SectRecord {
            id: "s3".to_owned(),
            name: "Lạc Hà Tông".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            region_id: Some("r13".to_owned()),
            hq_place_id: Some("l4".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_place(
        plid(51),
        PlaceRecord {
            id: "l51".to_owned(),
            name: "Hạc Đinh Thị".to_owned(),
            kind: Some("market".to_owned()),
            place_type: Some("market".to_owned()),
            region_id: Some("r13".to_owned()),
            holder: Some(Value::String("s3".to_owned())),
            open: Some(Value::Bool(true)),
            hidden: Some(false),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        plid(4),
        PlaceRecord {
            id: "l4".to_owned(),
            name: "Cựu Hà Viện".to_owned(),
            kind: Some("sect_hall".to_owned()),
            place_type: Some("sect_hall".to_owned()),
            region_id: Some("r13".to_owned()),
            holder: Some(Value::String("s3".to_owned())),
            open: Some(Value::Bool(true)),
            hidden: Some(false),
            ..PlaceRecord::default()
        },
    );
    db.markets.insert(
        "mk:s3".to_owned(),
        serde_json::from_str(r#"{"id":"mk:s3"}"#).unwrap_or_default(),
    );
    db.world.w_clock = serde_json::from_str(r#"{"year":1202,"season_i":0,"season":4808}"#).ok();
    db
}

/// `RC19-4A-01` (`P1`, `IC-W19-HIDDEN-LORE`):
/// Unrevealed secret chronicles (`data.secret == true` as in all 39/39 `y200_prestate.json`
/// records, plus `event_type == "hidden"` / `kind == "hidden"` / `data.hidden == true`) must
/// never leak into NPC dialogue (`news`, `about`, `ask_history`) or `co_nhan` `{npc_history}`.
/// Once uncovered via `data.uncovered == true` or `flag:world|chronicle_uncovered_<cid>`, they
/// become visible in both `verb_lore` and `co_nhan`.
#[test]
fn rc19_4a_01_secret_chronicles_hidden_from_npc_dialogue_and_co_nhan() -> Res {
    let (gd, lib) = gd_and_lib();
    let root = load_y200_fixture_root()?;
    let mut e2 = load_y200_event(&root, "e2")?;
    // Move e2 into the active season/place/news window so only secrecy can block it.
    e2.year = 1202;
    e2.season = 0;
    e2.news = Some(true);
    e2.places = vec![Value::String("l51".to_owned())];
    assert_eq!(
        e2.data
            .as_ref()
            .and_then(|d| d.get("secret"))
            .and_then(Value::as_bool),
        Some(true)
    );

    let mut db = make_base_world();
    db.upsert_person(pid(1), mk_person(1, "Lục Minh", 1, "l51", true));
    let mut speaker = mk_person(2, "Tô Vãn Chiếu", 2, "l51", false);
    speaker.traits = vec![Value::String("chronicler".to_owned())];
    db.upsert_person(pid(2), speaker);
    db.upsert_person(pid(15), mk_person(15, "Mạc Quy Khư", 4, "l51", false));
    db.upsert_tie(
        TieId::new(std::num::NonZeroU32::MIN),
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p15".to_owned(),
            ..TieRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(pid(1)));

    // Insert real y200 secret chronicle (`data.secret == true`) plus `kind == "hidden"`.
    db.upsert_event(eid(2), e2.clone());
    db.upsert_event(
        eid(901),
        EventRecord {
            id: "e901".to_owned(),
            year: 1202,
            season: 0,
            event_type: Some("story".to_owned()),
            kind: Some("hidden".to_owned()),
            text: "Secret hidden kind deed of Mạc Quy Khư.".to_owned(),
            news: Some(true),
            people: vec![Value::String("p15".to_owned())],
            places: vec![Value::String("l51".to_owned())],
            ..EventRecord::default()
        },
    );

    // 1. `news`, `about`, and `ask_history` must NOT leak `e2` or `e901`.
    let meta_en = InteractMeta {
        param: None,
        year: 1202,
        season: 0,
        abs_season: 4808,
        locale: "en",
    };
    let mut db_news = db.clone();
    let news_out = interact_npc_with_gd(&mut db_news, gd, pid(1), pid(2), "news", &meta_en);
    assert!(news_out.ok, "news failed: {}", news_out.reason);
    let news_txt = news_out.line.as_ref().map_or("", |l| l.text.as_str());
    assert!(
        !news_txt.contains("unglazed vase")
            && !news_txt.contains("Phù Tang")
            && !news_txt.contains("Secret hidden kind"),
        "secret chronicle leaked into `news`: {news_txt}"
    );
    let seen_news = db_news
        .people
        .get(pid(1))
        .and_then(|p| p.extras.get("seen_news_events"))
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    assert!(
        !seen_news.iter().any(|v| v == "e2" || v == "e901"),
        "secret chronicle was marked seen by `news`: {seen_news:?}"
    );

    let mut db_about = db.clone();
    let meta_about = InteractMeta {
        param: Some("p15"),
        ..meta_en
    };
    let about_out = interact_npc_with_gd(&mut db_about, gd, pid(1), pid(2), "about", &meta_about);
    assert!(about_out.ok, "about failed: {}", about_out.reason);
    let about_txt = about_out.line.as_ref().map_or("", |l| l.text.as_str());
    assert!(
        !about_txt.contains("unglazed vase")
            && !about_txt.contains("Phù Tang")
            && !about_txt.contains("Secret hidden kind"),
        "secret chronicle leaked into `about`: {about_txt}"
    );

    let mut db_hist = db.clone();
    let hist_out = interact_npc_with_gd(&mut db_hist, gd, pid(1), pid(2), "ask_history", &meta_en);
    assert!(hist_out.ok, "ask_history failed: {}", hist_out.reason);
    assert_eq!(
        hist_out.reason, "nothing_new",
        "ask_history should see nothing_new when only hidden/secret chronicles exist"
    );

    // 2. `co_nhan` `{npc_history}` must NOT leak `e2` or `e901` (must fall back to seclusion).
    let co_nhan_tpl = lib.get_event("co_nhan").must("co_nhan template")?;
    let mut co_live = materialize_event(&db, co_nhan_tpl, "p1", "p15", "", "pulse", "");
    assert_eq!(
        co_live.subs.get("npc_history").map(String::as_str),
        Some("sống ẩn dật")
    );
    localize_live_event(&mut co_live, gd, "en");
    assert!(
        co_live.text.contains("lived in seclusion") && !co_live.text.contains("Phù Tang"),
        "secret chronicle leaked into `co_nhan`: {}",
        co_live.text
    );

    // 3. Uncovering via `flag:world|chronicle_uncovered_N-hermits_sages-01` unlocks both paths.
    let mut db_uncovered = db.clone();
    db_uncovered.event_store.set_flag(EventFlagRecord {
        id: "flag:world|chronicle_uncovered_N-hermits_sages-01".to_owned(),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: "chronicle_uncovered_N-hermits_sages-01".to_owned(),
        value: Value::Bool(true),
        expires_season: Some(-1),
        ..EventFlagRecord::default()
    });
    let mut co_uncovered =
        materialize_event(&db_uncovered, co_nhan_tpl, "p1", "p15", "", "pulse", "");
    localize_live_event(&mut co_uncovered, gd, "en");
    assert!(
        co_uncovered.text.contains("unglazed vase"),
        "uncovered secret chronicle must surface in `co_nhan`: {}",
        co_uncovered.text
    );
    let unc_hist = interact_npc_with_gd(
        &mut db_uncovered,
        gd,
        pid(1),
        pid(2),
        "ask_history",
        &meta_en,
    );
    let unc_txt = unc_hist.line.as_ref().map_or("", |l| l.text.as_str());
    assert!(
        unc_txt.contains("unglazed vase"),
        "uncovered secret chronicle must surface in `ask_history`: {unc_txt}"
    );
    Ok(())
}

/// `RC19-4A-02` (`P1`, `IC-W19-HIDDEN-LORE`, ADR-0007):
/// Turn-0 `y200_prestate.json` `l51` chronicles (`e2796`, `e2795`, `e2323`) carry raw VI `text`,
/// `text_params: None`, and Tier-2 `data.{l10n_domain, l10n_id, l10n_field, l10n_subs}`.
/// Verifies EN resolution in `news`, `about`, `ask_history`, and `co_nhan` (both `LiveEvent` and
/// pending JSON) while proving `WorldDb` / `pending_event` remain byte-identical across locales.
#[test]
fn rc19_4a_02_y200_turn0_npc_lore_and_co_nhan_resolve_en_tier2_l10n_hash_pure() -> Res {
    let (gd, lib) = gd_and_lib();
    let root = load_y200_fixture_root()?;
    let e2796 = load_y200_event(&root, "e2796")?;
    let e2795 = load_y200_event(&root, "e2795")?;
    let e2323 = load_y200_event(&root, "e2323")?;
    assert!(e2796.text_params.is_none() && e2795.text_params.is_none());

    let mut db = make_base_world();
    db.upsert_person(
        pid(5267),
        mk_person(5267, "CensusMortal_11", 0, "l51", true),
    );
    db.upsert_person(pid(5350), mk_person(5350, "Cao Điệp", 1, "l51", false));
    let mut speaker = mk_person(641, "Ông Định Hóa", 1, "l51", false);
    speaker.traits = vec![Value::String("chronicler".to_owned())];
    db.upsert_person(pid(641), speaker);
    db.upsert_tie(
        TieId::new(std::num::NonZeroU32::MIN),
        TieRecord {
            id: "t1".to_owned(),
            a: "p5267".to_owned(),
            b: "p5350".to_owned(),
            ..TieRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(pid(5267)));
    db.upsert_event(eid(2323), e2323);
    db.upsert_event(eid(2795), e2795);
    db.upsert_event(eid(2796), e2796);

    // 1. `news` in EN vs VI: EN resolves Tier-2 `ev_a7h_201` log; `WorldDb` state is byte-identical.
    let mut db_en = db.clone();
    let mut db_vi = db.clone();
    let news_en = interact_npc_with_gd(
        &mut db_en,
        gd,
        pid(5267),
        pid(641),
        "news",
        &InteractMeta {
            param: None,
            year: 1202,
            season: 0,
            abs_season: 4808,
            locale: "en",
        },
    );
    let news_vi = interact_npc_with_gd(
        &mut db_vi,
        gd,
        pid(5267),
        pid(641),
        "news",
        &InteractMeta {
            param: None,
            year: 1202,
            season: 0,
            abs_season: 4808,
            locale: "vi",
        },
    );
    let en_line = news_en.line.as_ref().map_or("", |l| l.text.as_str());
    let vi_line = news_vi.line.as_ref().map_or("", |l| l.text.as_str());
    assert!(
        en_line.contains("felt spring qi awaken across the land at Hạc Đinh Thị")
            && !en_line.contains("cảm nhận linh khí"),
        "expected EN Tier-2 news text, got: {en_line}"
    );
    assert!(
        vi_line.contains("cảm nhận linh khí khai xuân"),
        "expected VI news text, got: {vi_line}"
    );
    assert_eq!(
        serde_json::to_string(&db_en.people.get(pid(5267))).must("ser en")?,
        serde_json::to_string(&db_vi.people.get(pid(5267))).must("ser vi")?,
        "ADR-0007 violation: `news` mutated actor state differently between EN and VI"
    );

    // 2. `about` on `p5350` (Cao Điệp) resolves `e2795` (`st_a7o_03_1`) in EN without raw VI.
    let mut db_about = db.clone();
    let about_en = interact_npc_with_gd(
        &mut db_about,
        gd,
        pid(5267),
        pid(641),
        "about",
        &InteractMeta {
            param: Some("p5350"),
            year: 1202,
            season: 0,
            abs_season: 4808,
            locale: "en",
        },
    );
    let about_txt = about_en.line.as_ref().map_or("", |l| l.text.as_str());
    assert!(
        about_txt.contains("hawking half an old copper seal") && !about_txt.contains("rao bán"),
        "expected EN Tier-2 deed in `about`, got: {about_txt}"
    );

    // 3. `ask_history` resolves both `e2796` and `e2795` in EN without raw VI.
    let mut db_hist = db.clone();
    let hist_en = interact_npc_with_gd(
        &mut db_hist,
        gd,
        pid(5267),
        pid(641),
        "ask_history",
        &InteractMeta {
            param: None,
            year: 1202,
            season: 0,
            abs_season: 4808,
            locale: "en",
        },
    );
    let hist_txt = hist_en.line.as_ref().map_or("", |l| l.text.as_str());
    assert!(
        hist_txt.contains("felt spring qi awaken")
            && hist_txt.contains("hawking half an old copper seal")
            && !hist_txt.contains("rao bán")
            && !hist_txt.contains("cảm nhận linh khí"),
        "expected EN Tier-2 history lines, got: {hist_txt}"
    );

    // 4. `co_nhan` materializes locale-invariant `LiveEvent` / pending JSON with `npc_history_en`
    //    and `npc_history_zh`, swapping cleanly at view time in `localize_live_event` and
    //    `localize_pending_event_json` without touching `WorldDb`.
    let co_nhan_tpl = lib.get_event("co_nhan").must("co_nhan template")?;
    let base_live = materialize_event(&db, co_nhan_tpl, "p5267", "p5350", "", "pulse", "");
    assert!(
        base_live
            .subs
            .get("npc_history")
            .is_some_and(|s| s.contains("rao bán")),
        "base subs.npc_history stays canonical VI for ADR-0007 invariance"
    );
    assert!(
        base_live
            .subs
            .get("npc_history_en")
            .is_some_and(|s| s.contains("hawking half an old copper seal")),
        "base subs.npc_history_en must carry resolved EN history: {:?}",
        base_live.subs.get("npc_history_en")
    );
    assert!(
        !db.world.extras.contains_key("w_locale"),
        "ADR-0007: materialize_event must never write w_locale"
    );

    let mut live_en = base_live.clone();
    localize_live_event(&mut live_en, gd, "en");
    assert!(
        live_en.text.contains("hawking half an old copper seal")
            && !live_en.text.contains("rao bán"),
        "co_nhan EN live text leaked VI: {}",
        live_en.text
    );

    let mut pending_json = live_event_to_pending_json(&base_live);
    let pending_obj = pending_json.as_object_mut().must("pending obj")?;
    localize_pending_event_json(pending_obj, gd, "en");
    let pending_en = pending_obj
        .get("text")
        .and_then(Value::as_str)
        .unwrap_or("");
    assert!(
        pending_en.contains("hawking half an old copper seal") && !pending_en.contains("rao bán"),
        "co_nhan EN pending JSON leaked VI: {pending_en}"
    );

    let mut pending_zh = live_event_to_pending_json(&base_live);
    let pending_zh_obj = pending_zh.as_object_mut().must("pending zh obj")?;
    localize_pending_event_json(pending_zh_obj, gd, "zh_CN");
    let zh_txt = pending_zh_obj
        .get("text")
        .and_then(Value::as_str)
        .unwrap_or("");
    assert!(
        !zh_txt.contains("rao bán") && !zh_txt.is_empty(),
        "co_nhan ZH pending JSON leaked raw VI: {zh_txt}"
    );
    Ok(())
}

/// `RC19-4A-03` (`P2`):
/// All 4 `co_duyen_*` breakthrough templates store stringified Python list literals in
/// `assets/data/l10n/zh_CN/events_templates.json`; runtime defensive parsing must render clean
/// Chinese prose on both `LiveEvent` and pending JSON without editing `assets/data/**`.
#[test]
fn rc19_4a_03_zh_cn_co_duyen_events_strip_python_list_literals_at_runtime() -> Res {
    let (gd, lib) = gd_and_lib();
    let mut db = make_base_world();
    db.upsert_person(pid(1), mk_person(1, "Lục Minh", 2, "l51", true));
    db.ledger.set_player_id_raw(Some(pid(1)));

    for tpl_id in [
        "co_duyen_chi_diem",
        "co_duyen_linh_duoc",
        "co_duyen_di_dan",
        "co_duyen_ngo_dao",
    ] {
        let tpl = lib.get_event(tpl_id).must(tpl_id)?;
        let base = materialize_event(&db, tpl, "p1", "", "", "pulse", "");

        let mut live_zh = base.clone();
        localize_live_event(&mut live_zh, gd, "zh_CN");
        assert!(
            !live_zh.text.trim().is_empty()
                && !live_zh.text.starts_with("['")
                && !live_zh.text.ends_with("']")
                && !live_zh.text.contains("', '")
                && live_zh.text.contains("Hạc Đinh Thị"),
            "zh_CN live text for {tpl_id} kept raw Python list syntax: {}",
            live_zh.text
        );

        let mut pending = live_event_to_pending_json(&base);
        let obj = pending.as_object_mut().must("pending obj")?;
        localize_pending_event_json(obj, gd, "zh_CN");
        let ptxt = obj.get("text").and_then(Value::as_str).unwrap_or("");
        assert_eq!(
            ptxt, live_zh.text,
            "pending JSON and LiveEvent zh_CN prose must match for {tpl_id}"
        );
    }
    Ok(())
}

/// `RC19-4A-04` (`P2`, `IC-W19-MERCY-TOAST`):
/// `apply_mercy_action` resolves `npc_name` from `db.people` (fallback `"the defeated cultivator"`,
/// never raw `offer.npc_id`), strips `(paid=0)` / `LT` debug syntax, and sets `out.paid = seized`
/// in the `"rob"` branch.
#[test]
fn rc19_4a_04_mercy_action_emits_resolved_npc_name_never_raw_person_id() -> Res {
    let mut db = make_base_world();
    db.upsert_person(pid(1), mk_person(1, "Lục Minh", 1, "l51", true));
    db.upsert_person(pid(5357), mk_person(5357, "Cao Điệp", 1, "l51", false));
    db.upsert_person(pid(5358), mk_person(5358, "   ", 1, "l51", false));
    db.ledger.set_player_id_raw(Some(pid(1)));
    db.ledger.seed_balance(&Holder::Player, 200.0);
    db.ledger.seed_balance(&Holder::Npc(pid(5357)), 100.0);
    db.ledger.seed_balance(&Holder::Npc(pid(5358)), 0.0);
    db.ledger.begin_season(&[pid(1), pid(5357), pid(5358)], &[]);

    let offer = MercyChoice {
        reason: "duel".to_owned(),
        cost_stones: 0.0,
        root_id: "p1".to_owned(),
        npc_id: "p5357".to_owned(),
    };

    // Spare with 0 cost: no `(paid=0)` and no `p5357`.
    let (sp_out, sp_msg) = apply_mercy_action(&mut db.clone(), &offer, "spare", 1202, 0, 4808);
    assert!(sp_out.ok && sp_out.granted && sp_out.paid == 0.0);
    assert_eq!(sp_msg, "Spared Cao Điệp.");
    assert!(!sp_msg.contains("p5357") && !sp_msg.contains("paid="));

    // Spare with >0 cost: clean Spirit Stones wording.
    let offer_paid = MercyChoice {
        cost_stones: 25.0,
        ..offer.clone()
    };
    let (sp2_out, sp2_msg) =
        apply_mercy_action(&mut db.clone(), &offer_paid, "spare", 1202, 0, 4808);
    assert!(sp2_out.ok && (sp2_out.paid - 25.0).abs() < 1e-6);
    assert_eq!(sp2_msg, "Spared Cao Điệp (+25 Spirit Stones).");

    // Rob with stones: `out.paid == seized` (`40.0`) and clean Spirit Stones wording (no `LT`).
    let (rob_out, rob_msg) = apply_mercy_action(&mut db.clone(), &offer, "rob", 1202, 0, 4808);
    assert!(rob_out.ok && !rob_out.granted);
    assert!(
        (rob_out.paid - 40.0).abs() < 1e-6,
        "got paid={}",
        rob_out.paid
    );
    assert_eq!(rob_msg, "Robbed Cao Điệp (+40 Spirit Stones).");
    assert!(!rob_msg.contains("p5357") && !rob_msg.contains("LT"));

    // Rob with 0 stones & blank NPC name -> fallback `"the defeated cultivator"`.
    let offer_blank = MercyChoice {
        npc_id: "p5358".to_owned(),
        ..offer.clone()
    };
    let (rob0_out, rob0_msg) =
        apply_mercy_action(&mut db.clone(), &offer_blank, "rob", 1202, 0, 4808);
    assert!(rob0_out.ok && rob0_out.paid == 0.0);
    assert_eq!(
        rob0_msg,
        "Searched the defeated cultivator, but found no Spirit Stones."
    );
    assert!(!rob0_msg.contains("p5358"));

    // Execute: resolved name, no raw PersonId.
    let (ex_out, ex_msg) = apply_mercy_action(&mut db, &offer, "execute", 1202, 0, 4808);
    assert!(ex_out.ok && !ex_out.granted);
    assert_eq!(ex_msg, "Executed Cao Điệp.");
    assert!(!ex_msg.contains("p5357"));
    Ok(())
}

/// `RC19-4A-05` (`P2`):
/// `EventEngine::resolve_event_with_gd` logs bilingual `text_params` (`"en"` + `"vi"`) and
/// `data.{template_id, l10n_domain, l10n_id, l10n_field, l10n_subs}` (ADR-0007 pure), and uses
/// localized `"succeeded"`/`"failed"` (`"thành công"`/`"thất bại"`) instead of `"ok"`/`"fail"`.
#[test]
fn rc19_4a_05_offscreen_npc_followup_logs_bilingual_l10n_metadata_never_raw_ok_fail() -> Res {
    let (gd, lib) = gd_and_lib();
    let mut db = make_base_world();
    db.upsert_person(pid(2), mk_person(2, "Tô Vãn Chiếu", 2, "l51", false));
    db.upsert_person(pid(3), mk_person(3, "Trần Huyền", 2, "l51", false));

    let tpl = lib
        .get_event("ev_fu_rival_revenge_call")
        .must("ev_fu_rival_revenge_call template")?;
    let live = materialize_event(&db, tpl, "p2", "p3", "", "npc", "");

    let mut engine = EventEngine::new(lib.clone(), EventEngineConfig::default());
    let mut rng = GodotPcg32::from_seed(1905);
    let ctx = TickCtx {
        year: 1202,
        season: 0,
        abs_season: 4808,
        seed: 1905,
        player_id: None,
        observer_only: true,
        news: Vec::new(),
    };
    let out = engine.resolve_event_with_gd(&mut db, Some(gd), &mut rng, &live, 0, &ctx);
    assert!(!out.blocked);
    assert!(
        !db.world.extras.contains_key("w_locale"),
        "ADR-0007: resolve_event_with_gd must never write w_locale"
    );

    let logged = db
        .events
        .iter()
        .find(|(_, e)| e.event_type.as_deref() == Some("npc_event"))
        .map(|(_, e)| e)
        .must("resolved npc_event chronicle")?;
    let tp = logged.text_params.as_ref().must("text_params")?;
    let en_log = tp.get("en").and_then(Value::as_str).unwrap_or("");
    let vi_log = tp.get("vi").and_then(Value::as_str).unwrap_or("");
    assert!(
        en_log.contains("Trần Huyền")
            && en_log.contains("Tô Vãn Chiếu")
            && en_log.contains("vengeance"),
        "expected EN followup log, got: {en_log}"
    );
    assert!(
        vi_log != en_log && !vi_log.is_empty(),
        "expected distinct VI followup log, got vi={vi_log:?} en={en_log:?}"
    );
    let data = logged.data.as_ref().must("event data")?;
    assert_eq!(
        data.get("template_id").and_then(Value::as_str),
        Some("ev_fu_rival_revenge_call")
    );
    assert_eq!(
        data.get("l10n_domain").and_then(Value::as_str),
        Some("events_hooks")
    );
    assert_eq!(
        data.get("l10n_id").and_then(Value::as_str),
        Some("ev_fu_rival_revenge_call")
    );
    assert_eq!(data.get("l10n_field").and_then(Value::as_str), Some("log"));
    assert!(
        data.get("l10n_subs")
            .and_then(Value::as_object)
            .and_then(|m| m.get("root"))
            .and_then(Value::as_str)
            == Some("Tô Vãn Chiếu")
    );

    // Fallback when `event.log` is empty: never `"— ok"` / `"— fail"`.
    let synthetic = LiveEvent {
        template_id: "synth_empty_log".to_owned(),
        source: "npc".to_owned(),
        source_domain: "events_templates".to_owned(),
        root_id: "p2".to_owned(),
        npc_id: "p3".to_owned(),
        place_id: "l51".to_owned(),
        title: "Night Ambush".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Stand fast".to_owned(),
            on_success: ChoiceOutcome {
                text: "Held".to_owned(),
                effects: Vec::new(),
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let mut db2 = make_base_world();
    db2.upsert_person(pid(2), mk_person(2, "Tô Vãn Chiếu", 2, "l51", false));
    let _ = engine.resolve_event_with_gd(&mut db2, Some(gd), &mut rng, &synthetic, 0, &ctx);
    let synth_ev = db2
        .events
        .iter()
        .map(|(_, e)| e)
        .next()
        .must("synthetic event")?;
    assert_eq!(synth_ev.text, "Night Ambush — succeeded");
    assert!(!synth_ev.text.contains("— ok") && !synth_ev.text.contains("— fail"));
    assert_eq!(
        synth_ev
            .text_params
            .as_ref()
            .and_then(|m| m.get("vi"))
            .and_then(Value::as_str),
        Some("Night Ambush — thành công")
    );
    Ok(())
}

/// `RC19-4A-06` (`P2`):
/// Turn-0 `y200_prestate.json` `quest_boards.l51` v1 board slots carry `offer_kind: "board"`,
/// `board_no_attitude: true`, `offerer_root_id: "p3"`, and `budget.tu_vi_max: 0.25` (a validation
/// ceiling, NOT a reward). Verifies:
/// (a) `list_board` parses `reward_tu_vi == 0.0` for all 3 slots;
/// (b) completing a board slot grants `tu_vi_gained == 0.0` and leaves issuer `p3` attitude intact;
/// (c) direct `"person"` quests still grant issuer attitude unless `board_no_attitude: true`.
#[test]
fn rc19_4a_06_y200_board_quests_grant_no_issuer_attitude_and_no_spurious_tu_vi_max() -> Res {
    let _ = gd_and_lib();
    let root = load_y200_fixture_root()?;
    let board_val = root
        .get("db")
        .unwrap_or(&root)
        .get("tables")
        .and_then(|t| t.get("quest_boards"))
        .and_then(|qbs| qbs.get("l51"))
        .cloned()
        .must("y200 quest_boards.l51")?;
    let board: QuestBoardRecord = serde_json::from_value(board_val).must("decode l51 board")?;

    let mut db = make_base_world();
    let p_player = pid(5267);
    let p_offerer = pid(3);
    let p_target = pid(641);
    db.upsert_person(p_player, mk_person(5267, "CensusMortal_11", 0, "l51", true));
    let mut offerer = mk_person(3, "Tô Vãn Chiếu", 2, "l4", false);
    offerer.sect_id = Some("s3".to_owned());
    offerer.attitude = Some(json!(20));
    db.upsert_person(p_offerer, offerer);
    let mut target = mk_person(641, "Ông Định Hóa", 1, "l51", false);
    target.sect_id = Some("s3".to_owned());
    db.upsert_person(p_target, target);
    db.ledger.set_player_id_raw(Some(p_player));
    db.ledger.seed_balance(&Holder::Player, 500.0);
    db.ledger.seed_balance(&Holder::Npc(p_offerer), 2_000.0);
    db.ledger.seed_balance(&Holder::Sect(sid(3)), 50_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s3".to_owned())), 80_000.0);
    db.ledger
        .begin_season(&[p_player, p_offerer, p_target], &[sid(3)]);
    db.quest_boards.insert("l51".to_owned(), board);

    // (a) All 3 pre-baked v1 slots parse `reward_tu_vi == 0.0` (NOT `budget.tu_vi_max == 0.25`).
    let offers = list_board(&db, "l51");
    assert_eq!(offers.len(), 3);
    for off in &offers {
        assert_eq!(
            off.reward_tu_vi, 0.0,
            "v1 board slot {} must not map budget.tu_vi_max into reward_tu_vi",
            off.id
        );
    }

    // (b) Accept and deliver `q_qt_a7_06_4807_8`: 0 tu_vi gained & issuer p3 attitude stays 20.
    let qid = "q_qt_a7_06_4807_8";
    let acc = execute_quest_action(
        &mut db,
        p_player,
        &QuestAction::Accept {
            place_id: "l51".to_owned(),
            quest_id: qid.to_owned(),
        },
        4808,
    );
    assert!(acc.ok, "accept failed: {}", acc.reason);
    mark_quest_stage_progress(&mut db, p_player, qid, 0);
    assert!(advance_quest_stage(&mut db, p_player, qid).ok);
    mark_quest_stage_progress(&mut db, p_player, qid, 1);
    assert!(advance_quest_stage(&mut db, p_player, qid).ok);
    assert!(trigger_stage_event(&mut db, p_player, qid, 4808).ok);
    let _ = on_event_resolved(&mut db, p_player, Some(qid));
    let del = deliver_quest(&mut db, p_player, qid, 4808);
    assert!(del.ok && del.status == "completed");
    assert_eq!(
        del.tu_vi_gained, 0.0,
        "board quest must not grant spurious budget.tu_vi_max"
    );
    let p3_att = db
        .people
        .get(p_offerer)
        .and_then(|p| p.attitude.as_ref())
        .and_then(Value::as_i64);
    assert_eq!(
        p3_att,
        Some(20),
        "board quest must NOT grant issuer attitude (got {p3_att:?})"
    );

    // (c) Direct `"person"` quest grants issuer attitude (+8 for ordinary), while explicit
    //     `board_no_attitude: true` suppresses it.
    let mut person_q = sim_data::QuestRecord {
        id: "q_direct_person".to_owned(),
        fields: sim_core::OrdMap::new(),
    };
    for (k, v) in [
        ("id", json!("q_direct_person")),
        ("player_id", json!("p5267")),
        ("status", json!("active")),
        ("source", json!("person")),
        ("kind", json!("ordinary")),
        ("title", json!("Direct Commission")),
        ("place_id", json!("l51")),
        ("issuer_id", json!("p3")),
        ("stage", json!(1)),
        ("total_stages", json!(1)),
        ("deadline_season", json!(4820)),
        ("reward_stones", json!(10.0)),
    ] {
        person_q.fields.insert(k.to_owned(), v);
    }
    let mut suppressed_q = person_q.clone();
    suppressed_q.id = "q_no_att_flag".to_owned();
    suppressed_q
        .fields
        .insert("id".to_owned(), json!("q_no_att_flag"));
    suppressed_q
        .fields
        .insert("board_no_attitude".to_owned(), json!(true));
    db.quests.insert(suppressed_q.id.clone(), suppressed_q);
    assert!(deliver_quest(&mut db, p_player, "q_no_att_flag", 4808).ok);
    assert_eq!(
        db.people
            .get(p_offerer)
            .and_then(|p| p.attitude.as_ref())
            .and_then(Value::as_i64),
        Some(20),
        "board_no_attitude: true must suppress issuer attitude gain"
    );

    db.quests.insert(person_q.id.clone(), person_q);
    assert!(deliver_quest(&mut db, p_player, "q_direct_person", 4808).ok);
    assert_eq!(
        db.people
            .get(p_offerer)
            .and_then(|p| p.attitude.as_ref())
            .and_then(Value::as_i64),
        Some(28),
        "direct ordinary person quest must still grant +8 issuer attitude"
    );
    Ok(())
}
