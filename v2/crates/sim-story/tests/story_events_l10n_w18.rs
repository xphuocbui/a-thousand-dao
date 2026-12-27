//! Wave 18 Sub-Lane `4A-story-events-l10n` regression suite (`RC18-4A-01`, `RC18-4A-02`,
//! contracts `IC-W18-M2-03`, `IC-W18-M2-04`, ADR-0007 deterministic `WorldDb`).

use std::path::PathBuf;

use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, RegionId};
use sim_data::{FsAssetSource, GameData, PersonRecord, PlaceRecord, RegionRecord};
use sim_state::WorldDb;
use sim_story::events::stories::materialize_event;
use sim_story::events::validator::roll_npc_events;
use sim_story::events::{
    ChoiceOutcome, EventChoice, EventEngine, EventEngineConfig, LiveEvent, StartStoryRequest,
    TemplateLibrary, event_l10n_domain, live_event_to_pending_json, localize_live_event,
    localize_pending_event_json,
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

fn pid(n: u32) -> PersonId {
    PersonId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn plid(n: u32) -> PlaceId {
    PlaceId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn rid(n: u32) -> RegionId {
    RegionId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn js<T: DeserializeOwned>(s: &str) -> Res<T> {
    serde_json::from_str(s).must("json")
}

fn load_gd() -> Res<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(&dir, None)).must("load assets/data")
}

fn mk_person(n: u32, name: &str, realm: i64, is_player: bool) -> Res<PersonRecord> {
    js(&format!(
        r#"{{"id":"p{n}","name":"{name}","alive":true,"is_player":{is_player},"gender":"male","age":28.0,"realm_index":{realm},"location_id":"l1","vitality":1.0}}"#
    ))
}

fn base_world() -> WorldDb {
    let mut db = WorldDb::new();
    db.regions.insert_with_id(
        rid(1),
        RegionRecord {
            id: "r1".to_owned(),
            name: "Đông Hải".to_owned(),
            ..RegionRecord::default()
        },
    );
    db.upsert_place(
        plid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Thanh Phong Trấn".to_owned(),
            region_id: Some("r1".to_owned()),
            kind: Some("city".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db
}

fn mk_ctx(year: i32, season: u32, seed: u64, player_id: Option<PersonId>) -> TickCtx {
    TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id,
        observer_only: player_id.is_none(),
        news: Vec::new(),
    }
}

/// `RC18-4A-01` (`P1`, `IC-W18-M2-03`, `IC-W18-M2-04`):
/// (a) Translates realm/history `subs` in both `localize_live_event` and `localize_pending_event_json`,
///     and resolves canonical domains via `event_l10n_domain`;
/// (b) `roll_npc_events` emits EN `text_params["en"]` + `l10n_*` metadata (`24/24` templates);
/// (c) `end_story_ref` emits bilingual `text_params` + `l10n_*` metadata (`log_done`/`log_failed`/`log_timeout`);
/// (d) Quest `"event"` stages (`source_domain == "quests"` / `quest_template_id`) localize title,
///     body, and `"Proceed"`/`"Tiếp tục"`/`"继续"` across `en`/`vi`/`zh_CN`.
#[test]
fn rc18_4a_01_event_subs_npc_logs_story_end_and_quest_event_l10n() -> Res {
    let gd = load_gd()?;
    let lib = TemplateLibrary::from_game_data(&gd);

    // (a1) `event_l10n_domain` resolves canonical domains even with empty `source_domain`.
    assert_eq!(
        event_l10n_domain("", "st_lang_dao_1", &gd),
        Some("events_stories")
    );
    assert_eq!(
        event_l10n_domain("", "ev_trait_ancient_text", &gd),
        Some("events_hooks")
    );
    assert_eq!(
        event_l10n_domain("", "linh_thao_hoang_da", &gd),
        Some("events_templates")
    );
    assert_eq!(event_l10n_domain("quests", "qev_q1_0", &gd), None);

    // (a2) Realm & history `subs` translation on live EN templates (`{npc_realm}`, `{npc_history}`).
    let mut db = base_world();
    db.upsert_person(pid(1), mk_person(1, "Lục Minh", 2, true)?);
    db.upsert_person(pid(2), mk_person(2, "Lý Tam", 4, false)?);
    db.ledger.set_player_id_raw(Some(pid(1)));

    let ambush_tpl = lib
        .get_event("cuop_tu_chan_duong")
        .must("cuop_tu_chan_duong")?;
    let mut ambush_live = materialize_event(&db, ambush_tpl, "p1", "p2", "", "pulse", "");
    assert_eq!(
        ambush_live.subs.get("npc_realm").map(String::as_str),
        Some("Hóa Thần")
    );
    let mut ambush_json = live_event_to_pending_json(&ambush_live);
    localize_live_event(&mut ambush_live, &gd, "en");
    assert!(
        ambush_live.text.contains("Deity Transformation"),
        "expected EN realm in live text, got: {}",
        ambush_live.text
    );
    assert!(
        !ambush_live.text.contains("Hóa Thần"),
        "VI realm leaked into EN live text: {}",
        ambush_live.text
    );
    let ambush_obj = ambush_json.as_object_mut().must("ambush pending obj")?;
    localize_pending_event_json(ambush_obj, &gd, "en");
    let pending_txt = ambush_obj.get("text").and_then(Value::as_str).unwrap_or("");
    assert!(
        pending_txt.contains("Deity Transformation") && !pending_txt.contains("Hóa Thần"),
        "expected EN realm in pending JSON text, got: {pending_txt}"
    );

    // Also verify stage-qualified realm + seclusion history (`sống ẩn dật`) translation in EN & ZH.
    let hist_tpl = lib
        .pulse_pool()
        .find(|t| t.text.contains("{npc_history}") || t.title.contains("{npc_history}"))
        .must("template using {npc_history}")?;
    let mut hist_live = materialize_event(&db, hist_tpl, "p1", "p2", "", "pulse", "");
    assert_eq!(
        hist_live.subs.get("npc_history").map(String::as_str),
        Some("sống ẩn dật")
    );
    hist_live
        .subs
        .insert("npc_realm".to_owned(), "Kết Đan Đại viên mãn".to_owned());
    let mut hist_en = hist_live.clone();
    localize_live_event(&mut hist_en, &gd, "en");
    assert!(
        hist_en.text.contains("lived in seclusion") && !hist_en.text.contains("sống ẩn dật"),
        "expected EN seclusion history, got: {}",
        hist_en.text
    );
    let mut hist_zh = hist_live.clone();
    localize_live_event(&mut hist_zh, &gd, "zh_CN");
    assert!(
        !hist_zh.text.contains("sống ẩn dật") && !hist_zh.text.contains("Kết Đan"),
        "VI token leaked into ZH text: {}",
        hist_zh.text
    );

    // (b) `roll_npc_events`: EN `text_params["en"]` + `l10n_*` metadata (`linh_thao_hoang_da`)
    //     plus coverage across all 24/24 `npc_capable` templates.
    let npc_capable: Vec<_> = lib.pulse_pool().filter(|t| t.npc_capable).collect();
    assert!(
        npc_capable.len() >= 24,
        "expected >= 24 npc_capable pulse templates, found {}",
        npc_capable.len()
    );
    for tpl in &npc_capable {
        let base_ev = materialize_event(&db, tpl, "p2", "", "", "npc", "");
        let mut en_ev = base_ev.clone();
        localize_live_event(&mut en_ev, &gd, "en");
        assert!(
            !en_ev.log.trim().is_empty() && en_ev.log != base_ev.log,
            "npc_capable template '{}' must have distinct EN log overlay (vi='{}', en='{}')",
            tpl.id,
            base_ev.log,
            en_ev.log
        );
    }

    let mut npc_db = base_world();
    if let Some(pl) = npc_db.places.get_mut(plid(1)) {
        pl.kind = Some("forest".to_owned());
    }
    for i in 2..=60 {
        npc_db.upsert_person(pid(i), mk_person(i, &format!("Trần Tu {i}"), 1, false)?);
    }
    let herb_tpl = lib
        .get_event("linh_thao_hoang_da")
        .must("linh_thao_hoang_da")?
        .clone();
    let mut herb_lib = TemplateLibrary::default();
    herb_lib.pulse_events.insert(herb_tpl.id.clone(), herb_tpl);
    let npc_engine = EventEngine::new(herb_lib, EventEngineConfig::default());
    let mut rng = GodotPcg32::from_seed(1801);
    let ctx = mk_ctx(1205, 1, 1801, None);
    let (eids, _) = roll_npc_events(&mut npc_db, &npc_engine, &mut rng, &ctx);
    assert!(
        !eids.is_empty(),
        "expected at least one NPC event for linh_thao_hoang_da"
    );
    assert!(
        !npc_db.world.extras.contains_key("w_locale"),
        "ADR-0007 violation: roll_npc_events must never write w_locale"
    );
    let npc_ev = npc_db.events.get(eids[0]).must("first npc_event record")?;
    let tp = npc_ev.text_params.as_ref().must("npc_event text_params")?;
    let en_log = tp.get("en").and_then(Value::as_str).unwrap_or("");
    let vi_log = tp.get("vi").and_then(Value::as_str).unwrap_or("");
    assert!(
        en_log.contains("discovered a wild spirit herb") && en_log.contains("Thanh Phong Trấn"),
        "expected EN NPC log, got: {en_log}"
    );
    assert!(
        vi_log.contains("linh thảo") && vi_log != en_log,
        "expected VI NPC log distinct from EN, got: {vi_log}"
    );
    let npc_data = npc_ev.data.as_ref().must("npc_event data")?;
    assert_eq!(
        npc_data.get("l10n_domain").and_then(Value::as_str),
        Some("events_templates")
    );
    assert_eq!(
        npc_data.get("l10n_id").and_then(Value::as_str),
        Some("linh_thao_hoang_da")
    );
    assert_eq!(
        npc_data.get("l10n_field").and_then(Value::as_str),
        Some("log")
    );
    assert!(
        npc_data
            .get("l10n_subs")
            .and_then(Value::as_object)
            .and_then(|m| m.get("root"))
            .and_then(Value::as_str)
            .is_some_and(|s| !s.is_empty()),
        "expected non-empty l10n_subs.root on npc_event"
    );

    // (c) `end_story_ref`: bilingual `text_params` + `l10n_*` metadata for done/failed/timed_out.
    let mut st_engine = EventEngine::new(lib.clone(), EventEngineConfig::default());
    let scopes = OrdMap::new();
    for (status, want_field, want_en_substr) in [
        ("done", "log_done", "unauthorized toll at Ngư Ca Landing"),
        (
            "failed",
            "log_failed",
            "investigation into the Ngư Ca Landing toll was cut short",
        ),
        ("timed_out", "log_timeout", "gradually faded into oblivion"),
    ] {
        let mut st_db = base_world();
        st_db.upsert_person(pid(1), mk_person(1, "Lục Minh", 1, true)?);
        let sres = st_engine.start_story(
            &mut st_db,
            &StartStoryRequest {
                story_id: "story_chronicle_lang_dao_03",
                root_id: "p1",
                scopes: &scopes,
                is_quest: false,
                year: 1205,
                season: 0,
                abs_season: 4820,
            },
        );
        assert!(sres.ok, "start_story failed for status={status}");
        let end_eid = st_engine
            .end_story(&mut st_db, &sres.instance_id, status, 1205, 1, 4821)
            .must("end_story event id")?;
        let end_rec = st_db.events.get(end_eid).must("story_end record")?;
        let end_tp = end_rec.text_params.as_ref().must("story_end text_params")?;
        let end_en = end_tp.get("en").and_then(Value::as_str).unwrap_or("");
        let end_vi = end_tp.get("vi").and_then(Value::as_str).unwrap_or("");
        assert!(
            end_en.contains(want_en_substr),
            "status={status}: expected EN '{want_en_substr}', got '{end_en}'"
        );
        assert!(
            !end_vi.is_empty() && end_vi != end_en,
            "status={status}: expected distinct VI log, got '{end_vi}'"
        );
        let end_data = end_rec.data.as_ref().must("story_end data")?;
        assert_eq!(
            end_data.get("l10n_domain").and_then(Value::as_str),
            Some("events_stories")
        );
        assert_eq!(
            end_data.get("l10n_id").and_then(Value::as_str),
            Some("story_chronicle_lang_dao_03")
        );
        assert_eq!(
            end_data.get("l10n_field").and_then(Value::as_str),
            Some(want_field)
        );
        assert_eq!(
            end_data
                .get("l10n_subs")
                .and_then(Value::as_object)
                .and_then(|m| m.get("player"))
                .and_then(Value::as_str),
            Some("Lục Minh")
        );
    }

    // (d) Quest `"event"` stage localization in BOTH `localize_pending_event_json` & `localize_live_event`.
    let qev_base = json!({
        "id": "qev_q100_2",
        "template_id": "qev_q100_2",
        "source": "quest",
        "source_domain": "quests",
        "quest_id": "q100",
        "quest_template_id": "qt_errand_patrol_duty",
        "stage_idx": 2,
        "title": "Hồi báo tình hình",
        "text": "Quay về Thanh Phong Trấn và tường trình đầy đủ những gì đã thấy.",
        "subs": {
            "place": "Thanh Phong Trấn",
            "offerer": "Trưởng Lão Lý"
        },
        "choices": [{
            "id": "choice_0",
            "label": "Proceed",
            "orig_idx": 0,
            "locked": false,
            "disabled": false,
            "on_success": {
                "text": "Quay về Thanh Phong Trấn và tường trình đầy đủ những gì đã thấy.",
                "effects": []
            }
        }]
    });

    let mut qev_en = qev_base.clone();
    let qev_en_obj = qev_en.as_object_mut().must("qev_en obj")?;
    localize_pending_event_json(qev_en_obj, &gd, "en");
    assert_eq!(
        qev_en_obj.get("title").and_then(Value::as_str),
        Some("Report your findings")
    );
    let qev_en_body = qev_en_obj.get("text").and_then(Value::as_str).unwrap_or("");
    assert!(
        qev_en_body.contains("Return to Thanh Phong Trấn"),
        "expected EN quest event body, got: {qev_en_body}"
    );
    let qev_en_ch = qev_en_obj["choices"][0].as_object().must("qev_en ch0")?;
    assert_eq!(
        qev_en_ch.get("label").and_then(Value::as_str),
        Some("Proceed")
    );
    assert_eq!(
        qev_en_ch["on_success"].get("text").and_then(Value::as_str),
        Some(qev_en_body)
    );

    let mut qev_vi = qev_base.clone();
    let qev_vi_obj = qev_vi.as_object_mut().must("qev_vi obj")?;
    localize_pending_event_json(qev_vi_obj, &gd, "vi");
    assert_eq!(
        qev_vi_obj.get("title").and_then(Value::as_str),
        Some("Hồi báo tình hình")
    );
    assert_eq!(
        qev_vi_obj["choices"][0]
            .get("label")
            .and_then(Value::as_str),
        Some("Tiếp tục")
    );

    let mut qev_zh = qev_base;
    let qev_zh_obj = qev_zh.as_object_mut().must("qev_zh obj")?;
    localize_pending_event_json(qev_zh_obj, &gd, "zh_CN");
    assert_eq!(
        qev_zh_obj["choices"][0]
            .get("label")
            .and_then(Value::as_str),
        Some("继续")
    );
    assert_ne!(
        qev_zh_obj.get("title").and_then(Value::as_str),
        Some("Hồi báo tình hình"),
        "zh_CN quest stage must not stay in raw VI"
    );

    // Same quest event localization through `localize_live_event`.
    let mut live_subs = OrdMap::new();
    live_subs.insert(
        "quest_template_id".to_owned(),
        "qt_errand_patrol_duty".to_owned(),
    );
    live_subs.insert("stage_idx".to_owned(), "2".to_owned());
    live_subs.insert("place".to_owned(), "Thanh Phong Trấn".to_owned());
    let qev_live_base = LiveEvent {
        template_id: "qev_q100_2".to_owned(),
        source: "quest".to_owned(),
        source_domain: "quests".to_owned(),
        title: "Hồi báo tình hình".to_owned(),
        text: "Quay về Thanh Phong Trấn.".to_owned(),
        subs: live_subs,
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Proceed".to_owned(),
            orig_idx: 0,
            on_success: ChoiceOutcome {
                text: "Quay về Thanh Phong Trấn.".to_owned(),
                effects: Vec::new(),
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let mut live_en = qev_live_base.clone();
    localize_live_event(&mut live_en, &gd, "en");
    assert_eq!(live_en.title, "Report your findings");
    assert!(live_en.text.contains("Return to Thanh Phong Trấn"));
    assert_eq!(live_en.choices[0].label, "Proceed");
    assert_eq!(live_en.choices[0].on_success.text, live_en.text);

    let mut live_vi = qev_live_base.clone();
    localize_live_event(&mut live_vi, &gd, "vi");
    assert_eq!(live_vi.title, "Hồi báo tình hình");
    assert_eq!(live_vi.choices[0].label, "Tiếp tục");

    let mut live_zh = qev_live_base;
    localize_live_event(&mut live_zh, &gd, "zh_CN");
    assert_eq!(live_zh.choices[0].label, "继续");

    Ok(())
}

/// `RC18-4A-02` (`P2`, `IC-W18-M2-03`): Locked choice `"hint"` populated from `lock_hint_vi`
/// in `live_event_to_pending_json` (all 679 VI choices + pre-existing save backfill), and
/// falls back to `lock_hint_en` in `localize_pending_event_json` for all 27 EN `events_templates`
/// choices while preserving overlay `"lock_hint"` precedence on `events_stories`.
#[test]
fn rc18_4a_02_locked_choice_hints_preserved_in_vi_and_en_templates() -> Res {
    let gd = load_gd()?;
    let lib = TemplateLibrary::from_game_data(&gd);
    let mut db = base_world();
    db.upsert_person(pid(1), mk_person(1, "Lục Minh", 0, true)?);
    db.upsert_person(pid(2), mk_person(2, "Lý Tam", 1, false)?);
    db.ledger.set_player_id_raw(Some(pid(1)));

    // 1. Live `events_templates` locked choice (`ev_a7p_59`: base `lock_hint_vi` / `lock_hint_en`,
    //    no `lock_hint` key in `l10n/en/events_templates.json`).
    let tpl = lib.get_event("ev_a7p_59").must("ev_a7p_59")?;
    let live = materialize_event(&db, tpl, "p1", "p2", "", "pulse", "");
    let locked_idx = live
        .choices
        .iter()
        .position(|c| c.locked && !c.lock_hint_vi.is_empty() && !c.lock_hint_en.is_empty())
        .must("expected locked choice with lock_hint_vi & lock_hint_en on ev_a7p_59")?;
    let want_vi = live.choices[locked_idx].lock_hint_vi.clone();
    let want_en = live.choices[locked_idx].lock_hint_en.clone();
    assert_ne!(want_vi, want_en);

    let pending = live_event_to_pending_json(&live);
    let ch_raw = pending["choices"][locked_idx]
        .as_object()
        .must("pending locked choice")?;
    assert_eq!(ch_raw.get("disabled").and_then(Value::as_bool), Some(true));
    assert_eq!(
        ch_raw.get("hint").and_then(Value::as_str),
        Some(want_vi.as_str()),
        "live_event_to_pending_json must populate VI lock_hint_vi into hint"
    );

    // Pre-existing save without `"hint"` backfills `lock_hint_vi` under `"vi"`.
    let mut vi_backfill = pending.clone();
    vi_backfill["choices"][locked_idx]
        .as_object_mut()
        .must("vi_backfill ch")?
        .remove("hint");
    localize_pending_event_json(
        vi_backfill.as_object_mut().must("vi_backfill obj")?,
        &gd,
        "vi",
    );
    assert_eq!(
        vi_backfill["choices"][locked_idx]
            .get("hint")
            .and_then(Value::as_str),
        Some(want_vi.as_str()),
        "vi localize_pending_event_json must backfill missing hint from lock_hint_vi"
    );

    // `"en"` falls back to `lock_hint_en`, overwriting the VI hint stamped by `live_event_to_pending_json`.
    let mut en_pending = pending;
    localize_pending_event_json(
        en_pending.as_object_mut().must("en_pending obj")?,
        &gd,
        "en",
    );
    assert_eq!(
        en_pending["choices"][locked_idx]
            .get("hint")
            .and_then(Value::as_str),
        Some(want_en.as_str()),
        "en localize_pending_event_json must fall back to lock_hint_en for events_templates"
    );

    // 2. Live `events_stories` locked choice: overlay `"lock_hint"` takes precedence over base `lock_hint_en`.
    let story_tpl = lib
        .events
        .values()
        .find(|t| {
            t.choices.iter().any(|c| {
                c.visible_when_locked
                    && !c.lock_hint_vi.is_empty()
                    && gd
                        .l10n_overlays
                        .resolve_record("en", "events_stories", &t.id)
                        .and_then(|r| r.get("choices"))
                        .and_then(sim_data::DataVal::as_list)
                        .and_then(|arr| arr.get(c.orig_idx))
                        .and_then(|ov| ov.get("lock_hint"))
                        .and_then(sim_data::DataVal::as_str)
                        .is_some_and(|s| !s.is_empty())
            })
        })
        .must("live events_stories template with overlay lock_hint")?;
    let mut story_live = materialize_event(&db, story_tpl, "p1", "p2", "", "story", "s1");
    let st_ch = story_live
        .choices
        .iter_mut()
        .find(|c| !c.lock_hint_vi.is_empty())
        .must("story choice with lock_hint_vi")?;
    st_ch.locked = true;
    st_ch.lock_hint_en = "SENTINEL_BASE_FALLBACK".to_owned();
    let st_orig_idx = st_ch.orig_idx;
    let st_vi_hint = st_ch.lock_hint_vi.clone();
    let want_ov_hint = gd
        .l10n_overlays
        .resolve_record("en", "events_stories", &story_tpl.id)
        .and_then(|r| r.get("choices"))
        .and_then(sim_data::DataVal::as_list)
        .and_then(|arr| arr.get(st_orig_idx))
        .and_then(|ov| ov.get("lock_hint"))
        .and_then(sim_data::DataVal::as_str)
        .must("overlay lock_hint")?
        .to_owned();
    let st_pos = story_live
        .choices
        .iter()
        .position(|c| c.orig_idx == st_orig_idx)
        .must("story choice pos")?;

    let mut st_pending = live_event_to_pending_json(&story_live);
    assert_eq!(
        st_pending["choices"][st_pos]
            .get("hint")
            .and_then(Value::as_str),
        Some(st_vi_hint.as_str())
    );
    localize_pending_event_json(
        st_pending.as_object_mut().must("st_pending obj")?,
        &gd,
        "en",
    );
    assert_eq!(
        st_pending["choices"][st_pos]
            .get("hint")
            .and_then(Value::as_str),
        Some(want_ov_hint.as_str()),
        "events_stories EN overlay lock_hint must take precedence over base lock_hint_en"
    );

    Ok(())
}
