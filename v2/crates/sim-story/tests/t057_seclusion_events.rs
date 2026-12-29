//! Wave 2 `T-057` (`RC-031`) regression tests for `sim-story`:
//! 1. `is_closed_door` reads `last_turn_mode` (as well as `turn_mode` and `closed_door`) and
//!    suppresses `roll_player_pulse` / `on_season_start` / `on_year_start` during closed-door turns.
//! 2. `explore_bonus` (`0.55`) boosts `roll_player_pulse` firing rate cleanly.
//! 3. `assets/data/events_cultivation.json` expands to 12 valid templates with complete EN/ZH_CN
//!    overlays and zero `validate_library` issues.

use std::error::Error;
use std::num::NonZeroU32;
use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, PersonId, PlaceId, RegionId, SectId};
use sim_data::{FsAssetSource, GameData, PersonRecord, PlaceRecord, RegionRecord, SectRecord};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::data_cache::install_from_game_data;
use sim_story::events::{
    EventEngine, EventEngineConfig, TemplateLibrary, clear_pending_event, deliver_player_event,
    has_pending_event_in_world, is_closed_door, localize_live_event,
    materialize::materialize_event, roll_player_pulse, validate_library,
};
use sim_world::tick_ctx::TickCtx;

type Res = Result<(), Box<dyn Error>>;

fn pid(n: u32) -> PersonId {
    PersonId::new(NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN))
}

fn load_real_gd() -> Result<GameData, Box<dyn Error>> {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let src = FsAssetSource::new(manifest_dir.join("../../../assets/data"), None);
    let gd = GameData::load(&src)?;
    install_from_game_data(&gd);
    Ok(gd)
}

fn mk_world(realm: i64) -> Result<WorldDb, Box<dyn Error>> {
    let mut db = WorldDb::new();
    let nz = NonZeroU32::MIN;
    let r: RegionRecord = serde_json::from_str(r#"{"id":"r1","continent_id":1}"#)?;
    db.regions.insert_with_id(RegionId::new(nz), r);
    let pl: PlaceRecord = serde_json::from_str(
        r#"{"id":"l1","name":"Thanh Vân Phong","region_id":"r1","kind":"peak","type":"son","danger":1}"#,
    )?;
    db.places.insert_with_id(PlaceId::new(nz), pl);
    let mut p1: PersonRecord = serde_json::from_str(
        r#"{"id":"p1","name":"Lâm Phong","alive":true,"is_player":true,"level":1,"level_peak":1,"age":30,"vitality":1,"location_id":"l1","tam_ma":25,"thien_phu":{"ngo_tinh":70,"can_cot":65,"than_hon":65,"khi_van":60,"dao_tam":70,"mi_luc":60,"nghi_luc":60},"linh_can":{"elements":{"moc":60,"hoa":60},"variants":{},"road":{}}}"#,
    )?;
    p1.realm_index = realm;
    let mut s: SectRecord =
        serde_json::from_str(r#"{"id":"s1","status":"active","alignment":"chinh"}"#)?;
    s.key = "alpha".to_owned();
    db.sects.insert_with_id(SectId::new(nz), s);
    p1.sect_id = Some("s1".to_owned());
    p1.sect_rank = Some("noi_mon".to_owned());
    db.upsert_person(pid(1), p1);
    db.ledger.set_player_id_raw(Some(pid(1)));
    db.ledger.seed_balance(&Holder::Player, 500.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 50_000.0);
    db.ledger.begin_season(&[pid(1)], &[SectId::new(nz)]);
    Ok(db)
}

fn mk_ctx(year: i32, season: u32, seed: u64) -> TickCtx {
    TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id: Some(pid(1)),
        observer_only: false,
        news: Vec::new(),
    }
}

#[test]
fn t057_is_closed_door_reads_last_turn_mode_and_suppresses_pulses_and_hooks() -> Res {
    let gd = load_real_gd()?;
    let lib = TemplateLibrary::from_game_data(&gd);
    let mut db = mk_world(2)?;

    // 1. Direct unit checks on `is_closed_door`.
    {
        let p = db.people.get_mut(pid(1)).ok_or("missing p1")?;
        assert!(!is_closed_door(p));
        p.extras
            .insert("last_turn_mode".to_owned(), json!("closed_door"));
        assert!(is_closed_door(p), "must detect last_turn_mode=closed_door");
        p.extras
            .insert("last_turn_mode".to_owned(), json!("be_quan"));
        assert!(is_closed_door(p), "must detect last_turn_mode=be_quan");
        p.extras
            .insert("last_turn_mode".to_owned(), json!("cultivate"));
        assert!(
            !is_closed_door(p),
            "open cultivate must NOT be treated as closed_door"
        );
        p.extras
            .insert("turn_mode".to_owned(), json!("closed_door"));
        assert!(
            is_closed_door(p),
            "legacy turn_mode=closed_door still works"
        );
        // RC-W2C-09 / NIT-01: null or empty turn_mode must fall back to last_turn_mode.
        p.extras
            .insert("last_turn_mode".to_owned(), json!("closed_door"));
        p.extras.insert("turn_mode".to_owned(), Value::Null);
        assert!(
            is_closed_door(p),
            "null turn_mode must fall back to last_turn_mode=closed_door"
        );
        p.extras.insert("turn_mode".to_owned(), json!(""));
        assert!(
            is_closed_door(p),
            "empty turn_mode must fall back to last_turn_mode=closed_door"
        );
        p.extras.shift_remove("turn_mode");
    }

    // 2. With `last_turn_mode = "closed_door"`, pulse + on_season_start + on_year_start stay silent.
    let cfg = EventEngineConfig {
        pulse_base: 1.0,
        ..Default::default()
    };
    let mut eng = EventEngine::new(lib, cfg);
    for i in 0..16u32 {
        let mut rng = GodotPcg32::from_seed(9100 + u64::from(i));
        let mut c = mk_ctx(1210 + i as i32, i % 4, 9100 + u64::from(i));
        assert!(
            roll_player_pulse(&mut db, &eng, pid(1), &mut rng, &c).is_none(),
            "pulse must be suppressed when last_turn_mode == closed_door"
        );
        clear_pending_event(&mut db);
        let _ = deliver_player_event(&mut db, &mut eng, pid(1), &mut rng, &mut c, false);
        assert!(
            !has_pending_event_in_world(&db),
            "deliver_player_event must suppress hooks & pulses during closed_door"
        );
    }

    // 3. Switching `last_turn_mode` back to `"cultivate"` immediately resumes pulses.
    db.people
        .get_mut(pid(1))
        .ok_or("missing p1")?
        .extras
        .insert("last_turn_mode".to_owned(), json!("cultivate"));
    let mut rng = GodotPcg32::from_seed(9201);
    let c = mk_ctx(1230, 1, 9201);
    assert!(
        roll_player_pulse(&mut db, &eng, pid(1), &mut rng, &c).is_some(),
        "switching last_turn_mode to cultivate must re-enable pulse delivery"
    );
    Ok(())
}

#[test]
fn t057_explore_bonus_boosts_pulse_delivery_rate() -> Res {
    let gd = load_real_gd()?;
    let lib = TemplateLibrary::from_game_data(&gd);
    let eng = EventEngine::new(lib, EventEngineConfig::default());

    let mut base_hits = 0usize;
    let mut explore_hits = 0usize;
    for i in 0..80u64 {
        let mut db_base = mk_world(1)?;
        let mut rng_b = GodotPcg32::from_seed(30_000 + i);
        let c = mk_ctx(1205, (i % 4) as u32, 30_000 + i);
        if roll_player_pulse(&mut db_base, &eng, pid(1), &mut rng_b, &c).is_some() {
            base_hits += 1;
        }

        let mut db_ex = mk_world(1)?;
        db_ex
            .people
            .get_mut(pid(1))
            .ok_or("missing p1")?
            .extras
            .insert("explore_bonus".to_owned(), json!(0.55));
        let mut rng_e = GodotPcg32::from_seed(30_000 + i);
        if roll_player_pulse(&mut db_ex, &eng, pid(1), &mut rng_e, &c).is_some() {
            explore_hits += 1;
        }
    }

    assert!(
        explore_hits > base_hits + 20,
        "explore_bonus=0.55 must substantially lift pulse rate (base={base_hits}/80, explore={explore_hits}/80)"
    );
    Ok(())
}

#[test]
fn t057_expanded_events_cultivation_validates_and_localizes_cleanly() -> Res {
    let gd = load_real_gd()?;
    assert_eq!(
        gd.events_cultivation.templates.len(),
        12,
        "events_cultivation.json must hold 12 authored cultivation/seclusion templates"
    );
    let lib = TemplateLibrary::from_game_data(&gd);
    assert_eq!(lib.cultivation_events.len(), 12);
    let issues = validate_library(&lib);
    assert!(
        issues.is_empty(),
        "validate_library must report zero issues after expanding events_cultivation.json: {issues:?}"
    );

    let db = mk_world(2)?;
    let pulse_ids: Vec<&str> = lib.pulse_pool().map(|t| t.id.as_str()).collect();
    for (id, tpl) in lib.cultivation_events.iter() {
        assert!(
            pulse_ids.contains(&id.as_str()),
            "cultivation template {id} must be reachable via pulse_pool()"
        );
        assert!(
            tpl.choices.len() >= 2,
            "cultivation template {id} must have >= 2 choices"
        );
        let live_vi = materialize_event(&db, tpl, "p1", "", "", "pulse", "");
        assert!(!live_vi.title.is_empty() && !live_vi.title.contains('{'));
        assert!(!live_vi.text.is_empty() && !live_vi.text.contains('{'));
        assert!(!live_vi.log.is_empty() && !live_vi.log.contains('{'));

        let mut live_en = live_vi.clone();
        localize_live_event(&mut live_en, &gd, "en");
        assert!(
            live_en.title != live_vi.title && !live_en.title.contains('{'),
            "EN title overlay missing or unresolved for {id}: '{}'",
            live_en.title
        );
        assert!(
            live_en.text != live_vi.text && !live_en.text.contains('{'),
            "EN text overlay missing or unresolved for {id}"
        );

        let mut live_zh = live_vi.clone();
        localize_live_event(&mut live_zh, &gd, "zh_CN");
        assert!(
            live_zh.title != live_vi.title && !live_zh.title.contains('{'),
            "zh_CN title overlay missing or unresolved for {id}: '{}'",
            live_zh.title
        );
        assert!(
            live_zh.text != live_vi.text && !live_zh.text.contains('{'),
            "zh_CN text overlay missing or unresolved for {id}"
        );
        let _ = Value::Null;
    }
    Ok(())
}

#[test]
fn rc_w2c_09_closed_door_skips_season_start_followups_but_drains_season_pass_queue() -> Res {
    let gd = load_real_gd()?;
    let lib = TemplateLibrary::from_game_data(&gd);
    let mut db = mk_world(2)?;
    db.people
        .get_mut(pid(1))
        .ok_or("missing p1")?
        .extras
        .insert("last_turn_mode".to_owned(), json!("closed_door"));

    let mut eng = EventEngine::new(lib, EventEngineConfig::default());
    // 1. Hook follow-up keyed on `on_season_start` MUST NOT fire while `is_closed_door` is true.
    let fu_ss = sim_data::EventFollowupRecord {
        id: "fu_ss_1".to_owned(),
        event_id: "ev_cult_meridian_resonance".to_owned(),
        root_id: "p1".to_owned(),
        hook: "on_season_start".to_owned(),
        due_season: 4840,
        wait_seasons: 20,
        ..Default::default()
    };
    db.event_store.set_followup(fu_ss);
    let mut rng = GodotPcg32::from_seed(9901);
    let mut c = mk_ctx(1210, 0, 9901);
    let _ = deliver_player_event(&mut db, &mut eng, pid(1), &mut rng, &mut c, true);
    assert!(
        !has_pending_event_in_world(&db),
        "on_season_start follow-up must stay suppressed during closed_door"
    );

    // 2. Hook follow-up keyed on `season_pass` MUST still drain & wake closed_door (v1 parity).
    let fu_sp = sim_data::EventFollowupRecord {
        id: "fu_sp_1".to_owned(),
        event_id: "ev_cult_meridian_resonance".to_owned(),
        root_id: "p1".to_owned(),
        hook: "season_pass".to_owned(),
        due_season: 4840,
        wait_seasons: 20,
        ..Default::default()
    };
    db.event_store.set_followup(fu_sp);
    let mut c2 = mk_ctx(1210, 1, 9902);
    let _ = deliver_player_event(&mut db, &mut eng, pid(1), &mut rng, &mut c2, true);
    assert!(
        has_pending_event_in_world(&db),
        "season_pass follow-up must still drain via drain_queue during closed_door"
    );
    Ok(())
}
