//! Wave 17 Sub-Lane `4A-story-events-interact` regression suite (`RC17-4A-01..07`,
//! contracts `IC-W17-M1-01`, `IC-W17-M1-02`, `IC-W17-M2-02..05`).

use std::path::PathBuf;

use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    CastLifeEventsDef, CastLifeScenarioDef, DataVal, FsAssetSource, GameData, PersonRecord,
    PlaceRecord, RegionRecord, ScenarioOutcomeDef,
};
use sim_state::{Holder, WorldDb};
use sim_story::{
    cast_life::arrivals::tick_s8_cast_life_from_gd,
    cast_life::marriages::tick_s8_marriages_with_claims,
    data_cache::{get_cached_story_data, install_from_game_data},
    events::conditions::Condition,
    events::pulse::{clear_pending_event, live_event_to_pending_json, store_pending_event},
    events::stories::{
        ChoiceOutcome, EventChoice, EventEffect, EventEngineConfig, EventTemplate, LiveEvent,
        StoryStage, StoryTemplate, TemplateLibrary, materialize_event,
    },
    events::{
        CombatCheckOutcome, EventEngine, ResolveOutcome, StartStoryRequest,
        close_story_if_terminal_stage, localize_live_event, localize_pending_event_json,
        localized_free_exit_choice, resolve_choice_with_combat, resolve_choice_with_gd,
    },
    evergreen::tick_s8_evergreen,
    interaction::{InteractMeta, interact_npc_with_gd},
    scripted::{ScriptedBranch, ScriptedEventDef, tick_s8_scripted},
};
use sim_world::tick_ctx::{ActorClaims, TickCtx};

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

fn sid(n: u32) -> SectId {
    SectId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn js<T: DeserializeOwned>(s: &str) -> Res<T> {
    serde_json::from_str(s).must("json")
}

fn load_gd() -> Res<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(&dir, None)).must("load assets/data")
}

fn mk_person(n: u32, name: &str, gender: &str, realm: i64, is_player: bool) -> Res<PersonRecord> {
    js(&format!(
        r#"{{"id":"p{n}","name":"{name}","alive":true,"is_player":{is_player},"gender":"{gender}","age":28.0,"realm_index":{realm},"location_id":"l1","sect_id":"s1","vitality":1.0}}"#
    ))
}

fn mk_place(n: u32, name: &str, region_id: &str) -> PlaceRecord {
    PlaceRecord {
        id: format!("l{n}"),
        name: name.to_owned(),
        region_id: Some(region_id.to_owned()),
        kind: Some("city".to_owned()),
        ..PlaceRecord::default()
    }
}

fn mk_region(n: u32, name: &str) -> RegionRecord {
    RegionRecord {
        id: format!("r{n}"),
        name: name.to_owned(),
        ..RegionRecord::default()
    }
}

fn mk_ctx(year: i32, season: u32, seed: u64, player_id: Option<PersonId>) -> TickCtx {
    let abs_season = i64::from(year) * 4 + i64::from(season);
    TickCtx {
        year,
        season,
        abs_season,
        seed,
        player_id,
        observer_only: player_id.is_none(),
        news: Vec::new(),
    }
}

fn base_world() -> WorldDb {
    let mut db = WorldDb::new();
    db.regions.insert_with_id(rid(1), mk_region(1, "Đông Hải"));
    db.regions.insert_with_id(rid(2), mk_region(2, "Tây Mạc"));
    db.upsert_place(plid(1), mk_place(1, "Thanh Phong Trấn", "r1"));
    db.upsert_place(plid(2), mk_place(2, "Sa Mạc Thành", "r2"));
    db
}

/// `RC17-4A-01` (`P0`, `IC-W17-M2-02`): `ascend_upper_realm` requires 4-wave Ascension Tribulation
/// when `tribulation_enabled == true` and not yet cleared; allows direct ascension when
/// `tribulation_enabled == false` or `ascension_tribulation_cleared == true`.
#[test]
fn rc17_4a_01_ascend_upper_realm_requires_tribulation_when_enabled() -> Res {
    let gd = load_gd()?;
    let lib = TemplateLibrary::from_game_data(&gd);
    let tpl = lib
        .get_event("ev_hook_pinnacle_hoa_than_110")
        .must("ev_hook_pinnacle_hoa_than_110")?;

    let mut db = base_world();
    let mut p1 = mk_person(1, "Lâm Đạo Tôn", "male", 4, true)?;
    p1.stage = 3;
    db.upsert_person(pid(1), p1);
    db.ledger.set_player_id_raw(Some(pid(1)));

    let live = materialize_event(&db, tpl, "p1", "", "", "hook", "on_season_start");
    let mut rng = GodotPcg32::from_seed(1701);
    let out = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &live, 3, 1250, 5000);
    assert!(out.ok, "choice 3 must resolve cleanly: {out:?}");
    assert!(
        out.pending_ascension_tribulation,
        "tribulation_enabled=true must set pending_ascension_tribulation"
    );
    assert!(
        !out.pending_ascension,
        "must not grant instant pending_ascension while tribulation is uncleared"
    );
    assert!(
        out.lines
            .iter()
            .any(|l| l == "ascend_upper_realm:requires_tribulation"),
        "expected requires_tribulation line, got {:?}",
        out.lines
    );
    let ms_blocked = db
        .people
        .get(pid(1))
        .must("p1")?
        .player_milestones
        .as_ref()
        .and_then(|m| m.get("ascended_upper_realm"))
        .and_then(Value::as_bool);
    assert_ne!(
        ms_blocked,
        Some(true),
        "must not stamp ascended_upper_realm before tribulation victory"
    );

    // Once `ascension_tribulation_cleared == true`, direct ascension proceeds.
    if let Some(p) = db.people.get_mut(pid(1)) {
        p.player_milestones = Some(json!({ "ascension_tribulation_cleared": true }));
    }
    let out_cleared = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &live, 3, 1250, 5001);
    assert!(out_cleared.ok);
    assert!(out_cleared.pending_ascension);
    assert!(!out_cleared.pending_ascension_tribulation);
    assert_eq!(
        db.people
            .get(pid(1))
            .must("p1")?
            .player_milestones
            .as_ref()
            .and_then(|m| m.get("ascended_upper_realm"))
            .and_then(Value::as_bool),
        Some(true)
    );

    // With `tribulation_enabled == false`, direct ascension proceeds without clearing tribulation.
    let mut gd_disabled = gd.clone();
    gd_disabled
        .tribulation_rules
        .config
        .insert("tribulation_enabled".to_owned(), DataVal::Bool(false));
    let mut p2 = mk_person(2, "Tô Phi Thăng", "female", 4, false)?;
    p2.stage = 3;
    db.upsert_person(pid(2), p2);
    let live_p2 = materialize_event(&db, tpl, "p2", "", "", "hook", "on_season_start");
    let out_off = resolve_choice_with_gd(
        &mut db,
        Some(&gd_disabled),
        &mut rng,
        &live_p2,
        3,
        1250,
        5002,
    );
    assert!(out_off.ok);
    assert!(out_off.pending_ascension);
    assert!(!out_off.pending_ascension_tribulation);
    assert_eq!(
        db.people
            .get(pid(2))
            .must("p2")?
            .player_milestones
            .as_ref()
            .and_then(|m| m.get("ascended_upper_realm"))
            .and_then(Value::as_bool),
        Some(true)
    );
    Ok(())
}

/// `RC17-4A-02` (`P1`, `IC-W17-M1-02`, `IC-W17-M2-03`): Tier-2 l10n overlays localize live &
/// pending-JSON events across `events_stories`, `events_hooks`, `events_templates`, and the
/// synthetic broke-player `free_exit_choice` fallback, while leaving `"vi"` untouched.
#[test]
fn rc17_4a_02_event_tier2_l10n_overlay_en_stories_hooks_templates_and_free_exit() -> Res {
    let mut gd = load_gd()?;
    let lib = TemplateLibrary::from_game_data(&gd);
    assert!(
        gd.l10n_overlays.loaded_domain_count() > 0,
        "live GameData must auto-load Tier-2 l10n overlays"
    );
    // Verify `data_cache` retains `l10n_overlays` even after `release_template_library_duplicates`.
    gd.release_template_library_duplicates();
    install_from_game_data(&gd);
    assert!(
        get_cached_story_data()
            .must("cached story data")?
            .l10n_overlays
            .loaded_domain_count()
            > 0
    );

    let mut db = base_world();
    let p1 = mk_person(1, "Lục Minh", "male", 1, true)?;
    let p2 = mk_person(2, "Lý Tam", "male", 1, false)?;
    db.upsert_person(pid(1), p1);
    db.upsert_person(pid(2), p2);
    db.ledger.set_player_id_raw(Some(pid(1)));

    // 1. `events_stories`: `st_a7o_03_2` -> "Waylaid by the Salt Kilns".
    let st_tpl = lib.get_event("st_a7o_03_2").must("st_a7o_03_2")?;
    let mut ev_vi = materialize_event(&db, st_tpl, "p1", "p2", "", "story", "s2");
    let orig_vi_title = ev_vi.title.clone();
    localize_live_event(&mut ev_vi, &gd, "vi");
    assert_eq!(ev_vi.title, orig_vi_title, "vi locale must be a no-op");
    assert_eq!(ev_vi.title, "Ngõ Lò Muối Chặn Đường");

    let mut ev_en = ev_vi.clone();
    localize_live_event(&mut ev_en, &gd, "en");
    assert_eq!(ev_en.title, "Waylaid by the Salt Kilns");
    assert!(
        ev_en.text.contains("Thanh Phong Trấn") && ev_en.text.contains("Lý Tam"),
        "EN text must substitute {{place}} and {{npc}}: {}",
        ev_en.text
    );
    assert!(
        ev_en.text.to_ascii_lowercase().contains("salt kilns"),
        "EN prose expected, got: {}",
        ev_en.text
    );
    assert!(
        !ev_en.choices.is_empty() && ev_en.choices[0].label != ev_vi.choices[0].label,
        "EN choices must be overlaid"
    );
    assert_ne!(
        ev_en.choices[0].on_success.text, ev_vi.choices[0].on_success.text,
        "EN choice outcome text must be overlaid"
    );

    // Pending-event JSON localization parity (`views/lifecycle_modals.rs` seam).
    let mut pending_val = live_event_to_pending_json(&ev_vi);
    let pending_obj = pending_val.as_object_mut().must("pending obj")?;
    localize_pending_event_json(pending_obj, &gd, "en");
    assert_eq!(
        pending_obj.get("title").and_then(Value::as_str),
        Some("Waylaid by the Salt Kilns")
    );
    assert!(
        pending_obj
            .get("text")
            .and_then(Value::as_str)
            .is_some_and(|s| s.contains("Thanh Phong Trấn") && s.contains("Lý Tam"))
    );
    assert_eq!(
        pending_obj
            .get("choices")
            .and_then(Value::as_array)
            .and_then(|a| a.first())
            .and_then(|c| c.get("label"))
            .and_then(Value::as_str),
        Some(ev_en.choices[0].label.as_str())
    );

    // 2. `events_hooks` & `events_templates` coverage.
    let hook_tpl = lib
        .get_event("ev_trait_ancient_text")
        .must("ev_trait_ancient_text")?;
    let mut hook_ev = materialize_event(&db, hook_tpl, "p1", "", "", "hook", "on_arrive");
    localize_live_event(&mut hook_ev, &gd, "en");
    assert_eq!(hook_ev.title, "Lost Ancient Text");

    let pulse_tpl = lib.get_event("lao_gia_ban_thao").must("lao_gia_ban_thao")?;
    let mut pulse_ev = materialize_event(&db, pulse_tpl, "p1", "p2", "", "pulse", "");
    localize_live_event(&mut pulse_ev, &gd, "en");
    assert_eq!(pulse_ev.title, "Old Herb Peddler");
    assert!(pulse_ev.text.contains("Lý Tam"));

    // 3. Synthesized broke-player `free_exit_choice` localization (0 LT player).
    let costly_tpl = EventTemplate {
        id: "st_a7o_03_2".to_owned(),
        source_domain: "events_stories".to_owned(),
        title: "Ngõ Lò Muối Chặn Đường".to_owned(),
        text: "Test {place}".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Pay".to_owned(),
            orig_idx: 0,
            stone_cost: 50.0,
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    let mut broke_ev = materialize_event(&db, &costly_tpl, "p1", "p2", "", "story", "s2");
    assert_eq!(broke_ev.choices.len(), 2, "broke player must get free exit");
    assert_eq!(broke_ev.choices[1].orig_idx, costly_tpl.choices.len());
    let mut broke_json = live_event_to_pending_json(&broke_ev);
    localize_live_event(&mut broke_ev, &gd, "en");
    let (en_lbl, en_txt) = localized_free_exit_choice("en");
    assert_eq!(en_lbl, "Leave quietly");
    assert_eq!(broke_ev.choices[1].label, en_lbl);
    assert_eq!(broke_ev.choices[1].on_success.text, en_txt);

    let broke_obj = broke_json.as_object_mut().must("broke obj")?;
    localize_pending_event_json(broke_obj, &gd, "en");
    assert_eq!(
        broke_obj
            .get("choices")
            .and_then(Value::as_array)
            .and_then(|a| a.get(1))
            .and_then(|c| c.get("label"))
            .and_then(Value::as_str),
        Some("Leave quietly")
    );
    assert_eq!(localized_free_exit_choice("vi").0, "Lặng lẽ rời đi");
    assert_eq!(localized_free_exit_choice("zh_CN").0, "悄然离去");
    Ok(())
}

/// `RC17-4A-03` (`P1`, `IC-W17-M2-04`): NPC `"help"` loan interaction accepts both bare (`"10"`,
/// `"loan"`) and prefixed (`"loan:10"`, `"LOAN:25"`, `"loan:"`) params while still rejecting
/// invalid negative/non-numeric amounts (`"loan:-5"`, `"loan:abc"`).
#[test]
fn rc17_4a_03_help_loan_accepts_both_bare_and_prefixed_amounts() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);

    let make_loan_db = || -> Res<WorldDb> {
        let mut db = base_world();
        let mut player = mk_person(1, "Người Chơi", "male", 1, true)?;
        player.sect_id = None;
        db.upsert_person(pid(1), player);
        for n in 2..=5u32 {
            let mut npc = mk_person(n, &format!("Bạn Hữu {n}"), "male", 1, false)?;
            npc.sect_id = None;
            npc.attitude = Some(json!(75));
            npc.met_player = Some(true);
            db.upsert_person(pid(n), npc);
            db.ledger.seed_balance(&Holder::Npc(pid(n)), 500.0);
        }
        db.ledger.set_player_id_raw(Some(pid(1)));
        db.ledger.seed_balance(&Holder::Player, 10.0);
        db.ledger
            .begin_season(&[pid(1), pid(2), pid(3), pid(4), pid(5)], &[]);
        Ok(db)
    };

    // Prefixed `"loan:10"` and `"LOAN:25"` both succeed with exact principals.
    let mut db1 = make_loan_db()?;
    let meta = |p: Option<&'static str>| InteractMeta {
        param: p,
        year: 1205,
        season: 0,
        abs_season: 4820,
        locale: "en",
    };
    let r1 = interact_npc_with_gd(
        &mut db1,
        &gd,
        pid(1),
        pid(2),
        "help",
        &meta(Some("loan:10")),
    );
    assert!(r1.ok && r1.reason.is_empty(), "loan:10 failed: {r1:?}");
    assert!((r1.stones_moved - 10.0).abs() < 1e-6);

    let r2 = interact_npc_with_gd(
        &mut db1,
        &gd,
        pid(1),
        pid(3),
        "help",
        &meta(Some("LOAN:25")),
    );
    assert!(r2.ok && r2.reason.is_empty(), "LOAN:25 failed: {r2:?}");
    assert!((r2.stones_moved - 25.0).abs() < 1e-6);

    // Invalid prefixed inputs still fail with `"invalid_amount"`.
    for bad in ["loan:-5", "loan:0", "loan:abc", "loan:loan"] {
        let mut db_bad = make_loan_db()?;
        let rb = interact_npc_with_gd(&mut db_bad, &gd, pid(1), pid(4), "help", &meta(Some(bad)));
        assert!(!rb.ok, "{bad} must be rejected");
        assert_eq!(rb.reason, "invalid_amount", "bad input {bad}: {rb:?}");
    }

    // Bare `"10"` and default `"loan"` also succeed identically.
    let mut db2 = make_loan_db()?;
    let r3 = interact_npc_with_gd(&mut db2, &gd, pid(1), pid(2), "help", &meta(Some("10")));
    assert!(r3.ok && r3.reason.is_empty(), "bare 10 failed: {r3:?}");
    assert!((r3.stones_moved - 10.0).abs() < 1e-6);

    let r4 = interact_npc_with_gd(&mut db2, &gd, pid(1), pid(3), "help", &meta(Some("loan")));
    assert!(r4.ok && r4.reason.is_empty(), "default loan failed: {r4:?}");
    assert!(r4.stones_moved > 0.0);

    // Verify `sub_b_v_map["loan"]` acceptance scoring is identical for `"loan:10"` vs `"10"`.
    let mut db_a = make_loan_db()?;
    let mut db_b = make_loan_db()?;
    for db_x in [&mut db_a, &mut db_b] {
        if let Some(n) = db_x.people.get_mut(pid(2)) {
            n.attitude = Some(json!(30));
        }
    }
    let ra = interact_npc_with_gd(
        &mut db_a,
        &gd,
        pid(1),
        pid(2),
        "help",
        &meta(Some("loan:10")),
    );
    let rb = interact_npc_with_gd(&mut db_b, &gd, pid(1), pid(2), "help", &meta(Some("10")));
    assert_eq!(ra.ok, rb.ok);
    assert_eq!(ra.reason, rb.reason);
    assert!((ra.stones_moved - rb.stones_moved).abs() < 1e-6);
    Ok(())
}

/// `RC17-4A-04` (`P1`): Trait grants route through `traits.json` categories across all 3 engines
/// (`events`, `scripted`, `cast_life`), preserving temporary `"gained"` fade rules, permanent
/// typed `"path"`/`"health"`/`"lifestyle"` buckets, 2-slot cap, and opposed eviction.
#[test]
fn rc17_4a_04_grant_trait_dispatches_by_traits_json_category_across_all_3_engines() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);

    let mut db = base_world();
    let p_ev = mk_person(1, "EventActor", "male", 1, true)?;
    let mut p_sc = mk_person(2, "ScriptActor", "male", 1, false)?;
    p_sc.cast_key = Some("ck_script_tr".to_owned());
    let mut p_cl = mk_person(3, "CastActor", "female", 1, false)?;
    p_cl.cast_key = Some("ck_cast_tr".to_owned());
    db.upsert_person(pid(1), p_ev);
    db.upsert_person(pid(2), p_sc);
    db.upsert_person(pid(3), p_cl);
    db.ledger.set_player_id_raw(Some(pid(1)));

    // 1. Events engine (`effects_apply.rs`): `"renowned"` (gained) is temporary; `"sword_heart"` (path) is typed.
    let mut rng = GodotPcg32::from_seed(1704);
    let ev = LiveEvent {
        template_id: "ev_tr_cat".to_owned(),
        source: "pulse".to_owned(),
        root_id: "p1".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Act".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![
                    EventEffect::Custom {
                        effect_type: "grant_trait".to_owned(),
                        payload: json!({ "trait": "renowned" }),
                    },
                    EventEffect::Custom {
                        effect_type: "grant_trait".to_owned(),
                        payload: json!({ "trait": "sword_heart" }),
                    },
                ],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev, 0, 1205, 4820);
    assert!(out.ok);
    let p1 = db.people.get(pid(1)).must("p1")?;
    let nt1 = p1.npc_traits.as_ref().must("p1 npc_traits")?;
    assert!(
        nt1.gained
            .iter()
            .any(|g| g.id == "renowned" && g.expires == 4820 + 40 && !g.authored),
        "event gained trait must expire at +40: {:?}",
        nt1.gained
    );
    assert!(!p1.traits.iter().any(|v| v.as_str() == Some("renowned")));
    assert!(nt1.path.iter().any(|t| t == "sword_heart"));
    assert!(!nt1.gained.iter().any(|g| g.id == "sword_heart"));

    // 2. Scripted engine (`scripted/mutations.rs`): routes gained/path/health/lifestyle by category.
    let mut muts = OrdMap::new();
    muts.insert(
        "grant_traits".to_owned(),
        json!(["renowned", "sword_heart", "cold_toxin", "tea_master"]),
    );
    let sc = ScriptedEventDef {
        id: "sc_tr_cat".to_owned(),
        year: 1205,
        season: 0,
        cast_key: "ck_script_tr".to_owned(),
        required_cast: vec!["ck_script_tr".to_owned()],
        branches: vec![ScriptedBranch {
            branch_id: "default".to_owned(),
            text_en: "ok".to_owned(),
            mutations: muts,
            ..ScriptedBranch::default()
        }],
        ..ScriptedEventDef::default()
    };
    let mut claims = ActorClaims::new();
    let mut ctx = mk_ctx(1205, 0, 17, Some(pid(1)));
    let sr = tick_s8_scripted(&mut db, &[sc], &mut rng, &mut claims, &mut ctx);
    assert_eq!(sr.fired, vec!["sc_tr_cat"]);
    let p2 = db.people.get(pid(2)).must("p2")?;
    let nt2 = p2.npc_traits.as_ref().must("p2 npc_traits")?;
    assert!(
        nt2.gained
            .iter()
            .any(|g| g.id == "renowned" && g.expires == 4820 + 40 && !g.authored)
    );
    assert!(!p2.traits.iter().any(|v| v.as_str() == Some("renowned")));
    assert!(nt2.path.iter().any(|t| t == "sword_heart"));
    assert!(nt2.health.iter().any(|t| t == "cold_toxin"));
    assert_eq!(nt2.lifestyle.as_deref(), Some("tea_master"));
    assert_eq!(
        nt2.gained.len(),
        1,
        "only gained traits belong in nt.gained"
    );

    // 3. Cast-life engine (`cast_life/scenario_effects.rs`): permanent path/health/lifestyle never expire in gained.
    let mut cl_fx = OrdMap::new();
    cl_fx.insert(
        "grant_traits".to_owned(),
        DataVal::List(vec![
            DataVal::Str("sword_heart".to_owned()),
            DataVal::Str("cold_toxin".to_owned()),
            DataVal::Str("tea_master".to_owned()),
            DataVal::Str("renowned".to_owned()),
        ]),
    );
    let mut slot0 = OrdMap::new();
    slot0.insert("cast_key".to_owned(), DataVal::Str("ck_cast_tr".to_owned()));
    let mut gd_cl = gd.clone();
    let mut cl_def = CastLifeEventsDef {
        max_scenarios_per_season: 4,
        max_courtships_per_season: 0,
        featured_cast: vec!["ck_cast_tr".to_owned()],
        ..CastLifeEventsDef::default()
    };
    cl_def.scenarios.intern(
        "cl_tr_cat".to_owned(),
        CastLifeScenarioDef {
            id: "cl_tr_cat".to_owned(),
            category: "test".to_owned(),
            year_min: 1200,
            year_max: 1300,
            cooldown_seasons: 1,
            max_fires: 5,
            actors: vec![DataVal::Map(Box::new(slot0))],
            outcomes: vec![ScenarioOutcomeDef {
                id: "ok".to_owned(),
                weight: 100.0,
                headline_en: "{a} trains".to_owned(),
                headline_vi: "{a} tu luyen".to_owned(),
                effects: cl_fx,
                ..ScenarioOutcomeDef::default()
            }],
            ..CastLifeScenarioDef::default()
        },
    );
    gd_cl.cast_life_events = cl_def;
    let mut cl_claims = ActorClaims::new();
    let mut cl_ctx = mk_ctx(1205, 0, 19, None);
    let cl_res = tick_s8_cast_life_from_gd(&mut db, &gd_cl, &mut cl_claims, &mut cl_ctx);
    assert_eq!(cl_res.event_ids.len(), 1);
    let p3 = db.people.get(pid(3)).must("p3")?;
    let nt3 = p3.npc_traits.as_ref().must("p3 npc_traits")?;
    assert!(nt3.path.iter().any(|t| t == "sword_heart"));
    assert!(nt3.health.iter().any(|t| t == "cold_toxin"));
    assert_eq!(nt3.lifestyle.as_deref(), Some("tea_master"));
    assert_eq!(nt3.gained.len(), 1);
    assert_eq!(nt3.gained[0].id, "renowned");
    assert_eq!(nt3.gained[0].expires, 4820 + 40);

    // 4. Opposed eviction and 2-slot cap on `"gained"`.
    let grant_ev = |tid_str: &str| LiveEvent {
        template_id: format!("ev_{tid_str}"),
        source: "pulse".to_owned(),
        root_id: "p1".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Act".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "grant_trait".to_owned(),
                    payload: json!({ "trait": tid_str }),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    // p1 currently holds ["renowned" (exp 4860)]. Add "battle_hardened" at 4824 (exp 4864).
    let _ = resolve_choice_with_gd(
        &mut db,
        Some(&gd),
        &mut rng,
        &grant_ev("battle_hardened"),
        0,
        1206,
        4824,
    );
    assert_eq!(
        db.people
            .get(pid(1))
            .must("p1")?
            .npc_traits
            .as_ref()
            .must("nt1")?
            .gained
            .len(),
        2
    );
    // Grant opposed "disgraced" at 4828 -> replaces "renowned" in-place!
    let _ = resolve_choice_with_gd(
        &mut db,
        Some(&gd),
        &mut rng,
        &grant_ev("disgraced"),
        0,
        1207,
        4828,
    );
    let g_after_opp = &db
        .people
        .get(pid(1))
        .must("p1")?
        .npc_traits
        .as_ref()
        .must("nt1")?
        .gained;
    assert_eq!(g_after_opp.len(), 2);
    assert!(g_after_opp.iter().any(|g| g.id == "disgraced"));
    assert!(!g_after_opp.iter().any(|g| g.id == "renowned"));
    assert!(g_after_opp.iter().any(|g| g.id == "battle_hardened"));

    // Grant 3rd gained trait "scarred" (notable) at 4832 -> evicts oldest ("battle_hardened", exp 4864 < 4868).
    let _ = resolve_choice_with_gd(
        &mut db,
        Some(&gd),
        &mut rng,
        &grant_ev("scarred"),
        0,
        1208,
        4832,
    );
    let g_after_cap = &db
        .people
        .get(pid(1))
        .must("p1")?
        .npc_traits
        .as_ref()
        .must("nt1")?
        .gained;
    assert_eq!(g_after_cap.len(), 2, "2-slot gained cap must hold");
    assert!(g_after_cap.iter().any(|g| g.id == "scarred"));
    assert!(g_after_cap.iter().any(|g| g.id == "disgraced"));
    assert!(!g_after_cap.iter().any(|g| g.id == "battle_hardened"));
    Ok(())
}

/// `RC17-4A-05` (`P1`, `IC-W17-M2-05`): Enforces `stage_entered_season` waits, exports
/// `close_story_if_terminal_stage`, and self-heals stuck terminal stories in `housekeeping`.
#[test]
fn rc17_4a_05_story_wait_seasons_and_terminal_end_status_closure() -> Res {
    let mut db = base_world();
    let p1 = mk_person(1, "Trần Thanh", "male", 1, true)?;
    db.upsert_person(pid(1), p1);
    db.ledger.set_player_id_raw(Some(pid(1)));

    let mut lib = TemplateLibrary::default();
    let mut end_logs = OrdMap::new();
    end_logs.insert(
        "done".to_owned(),
        "{player} completed the trial.".to_owned(),
    );
    lib.insert_story(StoryTemplate {
        id: "st_w17_test".to_owned(),
        name: "Trial Arc".to_owned(),
        timeout_seasons: 40,
        stages: vec![
            StoryStage {
                id: "s1".to_owned(),
                event_id: "ev_s1".to_owned(),
                conditions: Condition::Always,
                end_status: String::new(),
                wait_seasons: 0,
            },
            StoryStage {
                id: "s2".to_owned(),
                event_id: "ev_s2".to_owned(),
                conditions: Condition::Always,
                end_status: "done".to_owned(),
                wait_seasons: 3,
            },
        ],
        end_logs,
        ..StoryTemplate::default()
    });
    lib.insert_event(EventTemplate {
        id: "ev_s1".to_owned(),
        kind: "story".to_owned(),
        story_id: "st_w17_test".to_owned(),
        title: "Stage 1".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Proceed".to_owned(),
            on_success: ChoiceOutcome {
                text: "Advancing.".to_owned(),
                effects: vec![EventEffect::AdvanceStory {
                    next_stage: "s2".to_owned(),
                }],
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    lib.insert_event(EventTemplate {
        id: "ev_s2".to_owned(),
        kind: "story".to_owned(),
        story_id: "st_w17_test".to_owned(),
        title: "Stage 2 Finale".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Finish".to_owned(),
            on_success: ChoiceOutcome {
                text: "Finished without explicit story_end.".to_owned(),
                effects: Vec::new(),
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });

    let mut engine = EventEngine::new(lib.clone(), EventEngineConfig::default());
    let scopes = OrdMap::new();
    let sres = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_w17_test",
            root_id: "p1",
            scopes: &scopes,
            is_quest: false,
            year: 1200,
            season: 0,
            abs_season: 4800,
        },
    );
    assert!(sres.ok);
    let inst_id = sres.instance_id;

    // Resolve stage 1 at abs_season = 4805 -> `stage_entered_season = 4805`.
    let ev1 = materialize_event(
        &db,
        lib.get_event("ev_s1").must("ev_s1")?,
        "p1",
        "",
        &inst_id,
        "story",
        "s1",
    );
    let mut rng = GodotPcg32::from_seed(1705);
    let ctx1 = mk_ctx(1201, 1, 1, Some(pid(1)));
    let _ = engine.resolve_event(&mut db, &mut rng, &ev1, 0, &ctx1);
    assert_eq!(
        db.event_store
            .stories
            .get(&inst_id)
            .must("srec")?
            .extras
            .get("stage_entered_season")
            .and_then(Value::as_i64),
        Some(4805)
    );

    // At 4806 (`4806 - 4805 = 1 < 3`, even though `4806 - 4800 = 6 >= 3`), stage 2 must wait!
    let _ = engine.on_season_start(&mut db, "p1", 1201, 2, 4806);
    assert!(
        engine.drain_queue(&mut db, "p1", 1201, 2, 4806).is_none(),
        "stage 2 must respect wait_seasons relative to stage_entered_season"
    );

    // At 4808 (`4808 - 4805 == 3 >= 3`), stage 2 fires!
    let _ = engine.on_season_start(&mut db, "p1", 1202, 0, 4808);
    let ev2 = engine
        .drain_queue(&mut db, "p1", 1202, 0, 4808)
        .must("stage 2 event")?;
    assert_eq!(ev2.template_id, "ev_s2");

    // `close_story_if_terminal_stage` closes the active terminal story and logs `log_done`.
    let fake_out = ResolveOutcome {
        ok: true,
        success: true,
        ..ResolveOutcome::default()
    };
    assert!(close_story_if_terminal_stage(
        &mut db,
        &lib,
        &inst_id,
        "s2",
        &fake_out,
        (1202, 0, 4808),
    ));
    let closed = db.event_store.stories.get(&inst_id).must("closed srec")?;
    assert_eq!(closed.status, "done");
    assert_eq!(closed.ended_season, Some(4808));
    assert!(
        db.events.iter().any(|(_, e)| {
            e.event_type.as_deref() == Some("story_end")
                && e.kind.as_deref() == Some("done")
                && e.text.contains("completed the trial")
        }),
        "expected story_end chronicle entry with log_done"
    );

    // Legacy stuck terminal story (`stage_fired == active_stage`, `status == "active"`):
    // must NOT close while a pending event for that instance is still open, and MUST self-heal
    // on the next season tick once no pending event remains.
    let sres2 = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_w17_test",
            root_id: "p1",
            scopes: &scopes,
            is_quest: false,
            year: 1203,
            season: 0,
            abs_season: 4812,
        },
    );
    assert!(sres2.ok);
    let stuck_id = sres2.instance_id;
    if let Some(rec) = db.event_store.stories.get_mut(&stuck_id) {
        rec.stage = "s2".to_owned();
        rec.stage_fired = "s2".to_owned();
    }
    let pending_ev = materialize_event(
        &db,
        lib.get_event("ev_s2").must("ev_s2")?,
        "p1",
        "",
        &stuck_id,
        "story",
        "s2",
    );
    store_pending_event(&mut db, &pending_ev);
    let (_, _, closed_while_pending) = engine.on_season_start(&mut db, "p1", 1203, 1, 4813);
    assert_eq!(closed_while_pending, 0);
    assert_eq!(
        db.event_store.stories.get(&stuck_id).must("stuck")?.status,
        "active"
    );

    clear_pending_event(&mut db);
    let (_, _, closed_after_clear) = engine.on_season_start(&mut db, "p1", 1203, 2, 4814);
    assert_eq!(closed_after_clear, 1);
    let healed = db.event_store.stories.get(&stuck_id).must("healed")?;
    assert_eq!(healed.status, "done");
    assert_eq!(healed.ended_season, Some(4814));
    Ok(())
}

/// `RC17-4A-06` (`P1`, `[REGRESSION]`): Explicitly authored Luyện Khí `treasure` and `pill`
/// rewards (`linh_can_qua`, `dao_slip`, `tay_tuy_dan`) succeed while random/untemplated
/// `"treasure"` picks at Realm 0 still obey `per_realm[luyen_khi].treasures = []`.
#[test]
fn rc17_4a_06_explicit_authored_treasures_and_pills_granted_at_luyen_khi() -> Res {
    let gd = load_gd()?;
    let lib = TemplateLibrary::from_game_data(&gd);

    let mut db = base_world();
    let p1 = mk_person(1, "Luyện Khí Đệ Tử", "male", 0, true)?;
    let p2 = mk_person(2, "Đỗ Thanh Tiêu", "female", 1, false)?;
    db.upsert_person(pid(1), p1);
    db.upsert_person(pid(2), p2);
    db.ledger.set_player_id_raw(Some(pid(1)));

    let mut rng = GodotPcg32::from_seed(1706);

    // 1. Live `linh_can_qua_chin` choice 0 (`{"type": "treasure", "treasure": "linh_can_qua"}`).
    let lcq_tpl = lib
        .get_event("linh_can_qua_chin")
        .must("linh_can_qua_chin")?;
    let lcq_ev = materialize_event(&db, lcq_tpl, "p1", "p2", "", "pulse", "");
    let mut win_cb = |_db: &mut WorldDb,
                      _req: &sim_story::events::CombatCheckRequest<'_>,
                      _rng: &mut GodotPcg32| {
        Some(CombatCheckOutcome {
            won: true,
            lines: vec!["combat_victory".to_owned()],
        })
    };
    let out_lcq = resolve_choice_with_combat(
        &mut db,
        Some(&gd),
        &mut rng,
        &lcq_ev,
        0,
        (1201, 4804),
        Some(&mut win_cb),
    );
    assert!(
        out_lcq.ok && out_lcq.success,
        "linh_can_qua_chin: {out_lcq:?}"
    );
    assert!(
        db.items_by_owner("p1").iter().any(|&iid| {
            db.items
                .get(iid)
                .is_some_and(|it| it.template_id.as_deref() == Some("linh_can_qua"))
        }),
        "explicit linh_can_qua must be granted at Luyện Khí"
    );

    // 2. Live `st_tx_stele_3` choice 0 (`{"type": "treasure", "treasure": "dao_slip", "way_id": "tran_array"}`).
    let stele_tpl = lib.get_event("st_tx_stele_3").must("st_tx_stele_3")?;
    let stele_ev = materialize_event(&db, stele_tpl, "p1", "p2", "", "story", "s3");
    let out_stele = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &stele_ev, 0, 1201, 4805);
    assert!(
        out_stele.ok && out_stele.success,
        "st_tx_stele_3: {out_stele:?}"
    );
    assert!(
        db.items_by_owner("p1").iter().any(|&iid| {
            db.items.get(iid).is_some_and(|it| {
                it.template_id.as_deref() == Some("dao_slip")
                    && it.extras.get("way_id").and_then(Value::as_str) == Some("tran_array")
            })
        }),
        "explicit dao_slip must be granted at Luyện Khí"
    );

    // 3. Live `st_s2_dtt_3` choice 3 (`{"type": "pill", "recipe": "tay_tuy_dan"}`).
    let dtt_tpl = lib.get_event("st_s2_dtt_3").must("st_s2_dtt_3")?;
    let dtt_ev = materialize_event(&db, dtt_tpl, "p1", "p2", "", "story", "s3");
    let out_dtt = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &dtt_ev, 3, 1201, 4806);
    assert!(out_dtt.ok && out_dtt.success, "st_s2_dtt_3: {out_dtt:?}");
    assert!(
        db.items_by_owner("p1").iter().any(|&iid| {
            db.items
                .get(iid)
                .is_some_and(|it| it.template_id.as_deref() == Some("tay_tuy_dan"))
        }),
        "explicit tay_tuy_dan must be granted at Luyện Khí"
    );

    // 4. Random/untemplated `"treasure"` roll at Realm 0 still respects `treasures = []`.
    let rand_ev = LiveEvent {
        template_id: "ev_rand_tr".to_owned(),
        source: "pulse".to_owned(),
        root_id: "p1".to_owned(),
        choices: vec![EventChoice {
            id: "choice_0".to_owned(),
            label: "Roll".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "treasure".to_owned(),
                    payload: json!({}),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out_rand = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &rand_ev, 0, 1201, 4807);
    assert!(
        out_rand.lines.iter().any(|l| l == "treasure:empty"),
        "random untemplated treasure at Luyện Khí must stay empty: {:?}",
        out_rand.lines
    );
    Ok(())
}

/// `RC17-4A-07` (`P2`, `IC-W17-M1-01`): Cast-life marriage matcher never treats `sect_id: Some("")`
/// as same-sect across regions, and evergreen grand auction lots write `consignor_id: None`.
#[test]
fn rc17_4a_07_marriages_never_match_empty_sect_across_regions() -> Res {
    let mut db = base_world();
    let mut pa = mk_person(1, "Lý Thanh", "male", 1, false)?;
    pa.sect_id = Some(String::new());
    pa.location_id = Some("l1".to_owned());
    let mut pb = mk_person(2, "Trần Nguyệt", "female", 1, false)?;
    pb.sect_id = Some(String::new());
    pb.location_id = Some("l2".to_owned());
    db.upsert_person(pid(1), pa);
    db.upsert_person(pid(2), pb);

    let mut rng = GodotPcg32::from_seed(1707);
    for year in 1201..=1210 {
        let mut ctx = mk_ctx(year, 0, year as u64, None);
        let res = tick_s8_marriages_with_claims(&mut db, &mut rng, None, &mut ctx);
        assert!(
            res.pairs.is_empty(),
            "sectless NPCs in different regions must never marry in year {year}: {:?}",
            res.pairs
        );
    }

    // Moving `pb` into `l1` (same region) allows them to marry.
    let _ = db.set_person_location(pid(2), Some(plid(1)));
    let mut ctx_same = mk_ctx(1211, 0, 1211, None);
    let res_same = tick_s8_marriages_with_claims(&mut db, &mut rng, None, &mut ctx_same);
    assert_eq!(res_same.pairs.len(), 1);

    // Evergreen grand auction lots must set `consignor_id == None` (never `Some("")`).
    let mut auc_db = base_world();
    let mut s1 = sim_data::SectRecord {
        id: "s1".to_owned(),
        key: "alpha".to_owned(),
        name: "Alpha Sect".to_owned(),
        status: Some("active".to_owned()),
        ..sim_data::SectRecord::default()
    };
    s1.kind = Some("great".to_owned());
    auc_db.upsert_sect(sid(1), s1);
    if let Some(pl) = auc_db.places.get_mut(plid(1)) {
        pl.holder = Some(Value::String("s1".to_owned()));
    }
    let mut ledgers = OrdMap::new();
    ledgers.insert(
        "forced_cycles".to_owned(),
        json!([{ "cycle_id": "grand_auction" }]),
    );
    auc_db.world.w_world_ledgers = Some(ledgers);
    let mut eg_claims = ActorClaims::new();
    let mut eg_ctx = mk_ctx(1205, 0, 42, None);
    let eg_res = tick_s8_evergreen(&mut auc_db, &mut eg_claims, &mut eg_ctx);
    assert!(
        eg_res.cycles_triggered.iter().any(|c| c == "grand_auction"),
        "expected forced grand_auction cycle: {:?}",
        eg_res.cycles_triggered
    );
    let grand_items: Vec<_> = auc_db
        .items
        .iter()
        .filter(|(_, it)| {
            it.extras
                .get("evergreen_grand_lot")
                .and_then(Value::as_bool)
                == Some(true)
        })
        .collect();
    assert!(
        !grand_items.is_empty(),
        "expected evergreen grand auction to mint at least one grand lot"
    );
    for (_, it) in grand_items {
        assert!(
            it.consignor_id.is_none(),
            "evergreen grand lot must set consignor_id: None, got {:?}",
            it.consignor_id
        );
    }
    Ok(())
}
