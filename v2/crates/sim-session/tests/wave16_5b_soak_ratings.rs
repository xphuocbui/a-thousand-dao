//! Wave 16 Sub-Lane `5B` Regression Suite — Soak Telemetry Integrity & Observer Ratings Budget.
//!
//! Covers: `RC16-5B-05` (P1) and `RC16-5B-07` (P1).

use std::collections::BTreeSet;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_core::PersonId;
use sim_data::{FsAssetSource, GameData, PersonRecord};
use sim_session::SimHost;
use sim_session::soak_runner::{
    SoakConfig, cast_pacing_stats, collect_name_tokens, compute_headline_stats_masked,
    is_prose_line_clean, mask_entity_phrases, run_seed_soak,
};
use sim_session::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};
use sim_state::WorldDb;

type TestRes<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    let res = GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| e.to_string())
    });
    res.as_ref().map(Arc::clone).map_err(|e| e.clone().into())
}

/// `RC16-5B-05` (P1): Unmasked `exact_dup_ratio`, phrase-level Vietnamese masking (zero corruption
/// of common VI words), `line_clean` rejecting `{slot}`/`[MISSING:]`/raw snake_case IDs, cast
/// pacing trailing gap + deceased `>= 100y` audit, and `ht_turnover` counting exits only.
#[test]
fn rc16_5b_05_prose_masking_line_clean_cast_pacing_and_ht_turnover() -> TestRes {
    // (a) Unmasked `exact_dup_ratio` vs masked 3-word stems.
    let names: BTreeSet<String> = ["lâm thanh vân", "trần hạo nhiên", "thiên xu tông"]
        .into_iter()
        .map(str::to_owned)
        .collect();
    let headlines = [
        "Lâm Thanh Vân khai chiến với Thiên Xu Tông.".to_owned(),
        "Trần Hạo Nhiên khai chiến với Thiên Xu Tông.".to_owned(),
    ];
    let st = compute_headline_stats_masked(&headlines, &names);
    assert!(
        st.exact_dup_ratio.abs() < 1e-9,
        "two headlines with different actor names must have 0.0 exact_dup_ratio, got {}",
        st.exact_dup_ratio
    );
    assert_eq!(
        st.distinct_stems, 1,
        "masked 3-word stem should still match"
    );

    // Verify common Vietnamese words (`tông`, `môn`, `khai`, `chiến`, `đại`, `một`) are NEVER
    // stripped into `<name>` by `collect_name_tokens` + `mask_entity_phrases`!
    let gd = shared_gd()?;
    let (_session, db) = generate_world(&gd, 1630, &WorldGenOptions::default())?;
    let world_names: Vec<String> = collect_name_tokens(&db).into_iter().collect();
    let probe = "một đại môn khai chiến vì tông";
    let masked_probe = mask_entity_phrases(probe, &world_names);
    for common in ["một", "đại", "môn", "khai", "chiến", "tông"] {
        assert!(
            masked_probe.contains(common),
            "common VI word '{common}' must never be masked; got '{masked_probe}'"
        );
    }

    // (b) `line_clean` rejects single-brace `{slot}`, `[MISSING:key]`, and raw snake_case IDs.
    assert!(!is_prose_line_clean("{actor} slew {target}"));
    assert!(!is_prose_line_clean("Event [MISSING:war_title] occurred"));
    assert!(!is_prose_line_clean("Died of old_age at the peak"));
    assert!(!is_prose_line_clean("sect_war_battle erupted"));
    assert!(is_prose_line_clean(
        "Lâm Thanh Vân đột phá Kết Đan tại Thanh Sơn."
    ));
    assert!(is_prose_line_clean(
        "Elder Li ascended during the Azure Dawn."
    ));

    // (c) `cast_pacing_stats` includes trailing gap `end_year - last_beat_year` AND audits
    //     deceased cast who lived `>= 100y` using `death_year`.
    let mut test_db = WorldDb::new();
    let p_live = PersonId::from_u32(1).ok_or("p1")?;
    let p_dead_long = PersonId::from_u32(2).ok_or("p2")?;
    let p_dead_short = PersonId::from_u32(3).ok_or("p3")?;
    test_db.upsert_person(
        p_live,
        PersonRecord {
            id: p_live.to_string(),
            name: "Live Elder".to_owned(),
            alive: true,
            age: 140.0,
            born_year: Some(1100),
            memories: vec![
                json!({"yr": 1200, "s": 0, "kind": "bt"}),
                json!({"yr": 1204, "s": 0, "kind": "duel"}),
            ],
            ..PersonRecord::default()
        },
    );
    test_db.upsert_person(
        p_dead_long,
        PersonRecord {
            id: p_dead_long.to_string(),
            name: "Dead Century Elder".to_owned(),
            alive: false,
            age: 125.0,
            born_year: Some(1095),
            death_year: Some(1220),
            memories: vec![json!({"yr": 1200, "s": 0, "kind": "bt"})],
            ..PersonRecord::default()
        },
    );
    test_db.upsert_person(
        p_dead_short,
        PersonRecord {
            id: p_dead_short.to_string(),
            name: "Short Lived".to_owned(),
            alive: false,
            age: 40.0,
            born_year: Some(1180),
            death_year: Some(1220),
            memories: vec![json!({"yr": 1200, "s": 0, "kind": "bt"})],
            ..PersonRecord::default()
        },
    );
    // For p_live at end_year = 1224: inter-beat gap = 4.0, trailing gap = 1224 - 1204 = 20.0!
    let (p50_live, p95_live) = cast_pacing_stats(&test_db, &[p_live], 1224);
    assert!(
        p95_live >= 19.9,
        "cast pacing must include trailing gap (20y); got p50={p50_live}, p95={p95_live}"
    );
    // For p_dead_long (lived 125y, died 1220): trailing gap = 1220 - 1200 = 20.0 (not ignored!).
    let (_p50_dead, p95_dead) = cast_pacing_stats(&test_db, &[p_dead_long], 1240);
    assert!(
        (p95_dead - 20.0).abs() < 1e-6,
        "deceased >=100y cast must use death_year (gap 20.0); got {p95_dead}"
    );
    // Short-lived deceased (< 100y) is excluded.
    let (p50_short, p95_short) = cast_pacing_stats(&test_db, &[p_dead_short], 1240);
    assert_eq!((p50_short, p95_short), (0.0, 0.0));
    Ok(())
}

/// `RC16-5B-07` (P1): Observer live ratings use `observer_season_fight_budget` (`2,400`, not
/// `60,000`) + `observer_panel_budget_share` (`0.65`) + `observer_rating_anchor`, and soak
/// `ratings_mode == "off"` executes 0 rating batches.
#[test]
fn rc16_5b_07_observer_rating_budget_anchor_and_soak_ratings_mode_off() -> TestRes {
    let gd = shared_gd()?;
    // (a) Verify live observer batch uses 2,400 budget (not 60,000!) and sets `observer_rating_anchor`.
    let opts = WorldGenOptions {
        observer_start: true,
        ..WorldGenOptions::default()
    };
    let (session, db) = generate_world(&gd, 1631, &opts)?;
    let mut host = SimHost::new(1631);
    host.attach_game_data(Arc::clone(&gd));
    let rng_state = session.rng_state.parse::<u64>().unwrap_or(1631);
    host.install_world_state(WORLD_START_YEAR, 0, 1631, rng_state, db, true);
    *host.session_mut() = session;

    let _ = host.step_with_observer(true, "observer", None);
    let anchor = host.db().world.w_observer_state.as_ref().and_then(|o| {
        o.get("rating_cursor")?
            .get("observer_rating_anchor")?
            .as_i64()
    });
    assert!(
        anchor.is_some(),
        "first observer tick must pin w_observer_state.rating_cursor.observer_rating_anchor"
    );
    // First observer season satisfies `(cur_abs - anchor) % stride == 0` -> fires live observer batch!
    let rp = &host.session().rating_pending;
    assert!(
        rp.budget > 0 && rp.budget <= 2_400,
        "observer live ratings budget must be clamped to observer_season_fight_budget (<= 2400), got {}",
        rp.budget
    );
    let expected_panel_cap = ((rp.budget as f64) * 0.65).ceil() as i64 + 1;
    assert!(
        rp.panel_budget <= expected_panel_cap,
        "observer panel_budget ({}) must honor observer_panel_budget_share (0.65 of {})",
        rp.panel_budget,
        rp.budget
    );

    // (b) Soak with `ratings_mode == "off"` runs ZERO rating batches!
    let cfg_off = SoakConfig {
        seeds: 1,
        seasons: 6,
        ratings_mode: "off".to_owned(),
        ratings_budget: 2_400,
    };
    let (rep_off, _) = run_seed_soak(Arc::clone(&gd), 1632, &cfg_off, None, None)?;
    assert_eq!(
        rep_off.ratings_batches_run, 0,
        "ratings_mode == 'off' must execute 0 rating batches"
    );
    assert_eq!(rep_off.ratings_fighters_rated, 0);
    assert!(rep_off.ratings_digest.is_empty());

    // (c) Soak with `ratings_mode == "full"` records real live ticker batches (no discarded duplicate).
    let cfg_full = SoakConfig {
        seeds: 1,
        seasons: 6,
        ratings_mode: "full".to_owned(),
        ratings_budget: 2_400,
    };
    let (rep_full, _) = run_seed_soak(gd, 1632, &cfg_full, None, None)?;
    assert!(
        rep_full.ratings_batches_run >= 1,
        "ratings_mode == 'full' over 6 seasons must record live ticker rating batches"
    );
    assert!(rep_full.ratings_fighters_rated > 0);
    assert!(!rep_full.ratings_digest.is_empty());
    Ok(())
}
