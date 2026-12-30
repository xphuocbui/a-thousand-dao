//! Wave 14 Sub-Lane `5B` Mandatory Regression Suite — Lifecycle, Soak Gates & Modal Priority.
//!
//! Covers: `RC14-5B-01` (P0), `RC14-5B-09` (P1), `RC14-5B-10` (P1), `RC14-5B-21` (P2),
//! `RC14-5B-22` (P2), `RC14-5B-30` (P2), plus `RC14-5C-37`.

use std::collections::BTreeMap;
use std::io::Read;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, U64Str, ViewReq, WireRequest};
use sim_core::{OrdMap, PersonId};
use sim_data::{FsAssetSource, GameData};
use sim_session::SimHost;
use sim_session::soak_runner::{
    SeedSoakReport, compute_arc_timeout_pct, compute_headline_stats, evaluate_35_checks,
};
use sim_state::{Holder, MoneyCause, WorldDb, import_godot_json_save};

type TestRes<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    let res = GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| e.to_string())
    });
    match res {
        Ok(gd) => Ok(Arc::clone(gd)),
        Err(e) => Err(e.clone().into()),
    }
}

fn load_y200_host(observer: bool) -> TestRes<SimHost> {
    let gd = shared_gd()?;
    let y200_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&y200_path)?;
    let mut text = String::new();
    file.read_to_string(&mut text)?;
    let save = import_godot_json_save(text.as_bytes())?;
    let mut host = SimHost::new(2026);
    host.attach_game_data(gd);
    let year = i32::try_from(save.session.year).unwrap_or(0);
    let season = u32::try_from(save.session.season.max(0)).unwrap_or(0);
    let rng_state = save.session.rng_state.parse::<u64>().unwrap_or(2026);
    host.install_world_state(year, season, 2026, rng_state, save.db, observer);
    Ok(host)
}

fn post_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn post_view(host: &mut SimHost, view: ViewReq) -> TestRes<Reply> {
    let req = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn pick_two_npcs(host: &SimHost) -> TestRes<(PersonId, PersonId)> {
    let player_id = host.db().ledger.player_id();
    let mut list = host.db().living().iter().copied().filter(|&pid| {
        Some(pid) != player_id
            && host
                .db()
                .people
                .get(pid)
                .is_some_and(|p| !p.is_beast && !p.is_player && !p.name.trim().is_empty())
    });
    Ok((list.next().ok_or("npc a")?, list.next().ok_or("npc b")?))
}

/// `RC14-5B-09` (P1): `PossessNpc` blocks while embodied even if `observer_mode == true`, rejects
/// archived stubs/empty names, settles fractional purse remainder (`IC-W14-M1-04`), resets
/// `season_time_used = 0.0`, releases ALL arc role actors + clears `agent["arc_id"]` + writes
/// `pair_cooldowns`, and syncs `w_observer_state`.
#[test]
fn rc14_5b_09_possess_npc_guards_fractional_lt_arcs_and_observer_state() -> TestRes {
    let mut host = load_y200_host(true)?;
    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;
    let (npc_a, npc_b) = pick_two_npcs(&host)?;

    // 1. Even with `observer_mode == true`, PossessNpc refuses while `player_id` is non-empty.
    assert!(!host.session().player_id.is_empty());
    let emb_err = post_cmd(
        &mut host,
        Command::PossessNpc {
            person_id: npc_a.to_string(),
        },
    )?;
    assert!(
        matches!(emb_err, Reply::Error { ref error } if error.code == "already_embodied"),
        "expected already_embodied, got {emb_err:?}"
    );

    // Detach cleanly to Observer.
    let _ = post_cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;

    // 2. Archived stub is refused.
    if let Some(p) = host.db_mut().people.get_mut(npc_b) {
        p.extras
            .insert("archived_stub".to_owned(), Value::Bool(true));
    }
    let stub_err = post_cmd(
        &mut host,
        Command::PossessNpc {
            person_id: npc_b.to_string(),
        },
    )?;
    assert!(
        matches!(stub_err, Reply::Error { ref error } if error.code == "target_compacted"),
        "archived_stub must be refused: {stub_err:?}"
    );
    if let Some(p) = host.db_mut().people.get_mut(npc_b) {
        p.extras.shift_remove("archived_stub");
    }

    // 3. Give `npc_a` fractional balance (`123.4`) and a 2-lead emergent arc with `npc_b`.
    let cur = host.db().ledger.balance(&Holder::Npc(npc_a));
    if cur > 0.0 {
        let _ = host.db_mut().ledger.burn(
            &Holder::Npc(npc_a),
            cur,
            &MoneyCause::Custom("t".to_owned()),
        );
    }
    let _ = host.db_mut().ledger.mint(
        &Holder::Npc(npc_a),
        123.4,
        &MoneyCause::Custom("t".to_owned()),
    );
    let (a_s, b_s) = (npc_a.to_string(), npc_b.to_string());
    let mut amap = OrdMap::new();
    amap.insert(
        "active".to_owned(),
        json!([{
            "arc_id": "arc_poss_1",
            "state": "STAGE_ACTIVE",
            "roles": { "lead_a": a_s, "lead_b": b_s }
        }]),
    );
    amap.insert(
        "actor_claims".to_owned(),
        json!({
            a_s.clone(): { "owner": "arc", "ref_id": "arc_poss_1", "until_season": 9999 },
            b_s.clone(): { "owner": "arc", "ref_id": "arc_poss_1", "until_season": 9999 }
        }),
    );
    host.db_mut().world.w_npc_arcs = Some(amap);
    for pid in [npc_a, npc_b] {
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.agent = Some(json!({ "arc_id": "arc_poss_1", "state": "in_arc" }));
        }
    }
    host.session_mut().season_time_used = 0.75;

    let ok = post_cmd(
        &mut host,
        Command::PossessNpc {
            person_id: a_s.clone(),
        },
    )?;
    assert!(
        matches!(ok, Reply::ActionAck { .. }),
        "possess failed: {ok:?}"
    );
    assert!(
        (host.db().ledger.balance(&Holder::Player) - 123.0).abs() < 1e-6,
        "fractional remainder 0.4 must be settled on possess"
    );
    assert!(host.db().ledger_gap().abs() < 1e-5);
    assert!((host.session().season_time_used - 0.0).abs() < 1e-9);

    let arcs = host.db().world.w_npc_arcs.as_ref().expect("w_npc_arcs");
    let claims = arcs
        .get("actor_claims")
        .and_then(Value::as_object)
        .expect("claims");
    assert!(!claims.contains_key(&a_s) && !claims.contains_key(&b_s));
    assert!(
        arcs.get("pair_cooldowns")
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty())
    );
    for pid in [npc_a, npc_b] {
        assert!(
            host.db()
                .people
                .get(pid)
                .and_then(|p| p.agent.as_ref()?.get("arc_id"))
                .is_none()
        );
    }
    assert_eq!(
        host.db()
            .world
            .w_observer_state
            .as_ref()
            .and_then(|m| m.get("session_mode"))
            .and_then(Value::as_str),
        Some("POSSESSED_SANDBOX")
    );
    Ok(())
}

/// `RC14-5B-10` (P1): Continue-mode peaceful retirement preserves heir estate and enters
/// `"succession"`; `FinalizeSandboxDeath` refuses detached/`ended` and living hosts even when
/// `life_over == true`, marks `prior_player = true`, and resets `season_time_used = 0.0`.
#[test]
fn rc14_5b_10_continue_peaceful_retirement_and_finalize_sandbox_death_guards() -> TestRes {
    let mut host = load_y200_host(false)?;
    let pid = host.db().ledger.player_id().expect("player");
    host.session_mut().playthrough_mode = "continue".to_owned();
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        500.0,
        &MoneyCause::Custom("estate".to_owned()),
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 4;
        p.level = 110;
    }
    let ret = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: true,
        },
    )?;
    assert!(
        matches!(ret, Reply::ActionAck { .. }),
        "continue retire: {ret:?}"
    );
    assert_eq!(host.session().playthrough_status, "succession");
    assert!(host.db().ledger.balance(&Holder::Player) >= 500.0);

    // `FinalizeSandboxDeath` refuses living host even if `life_over == true`, refuses when
    // detached, and sets `prior_player = true` + `season_time_used = 0.0` when deceased.
    let mut sb = load_y200_host(false)?;
    let spid = sb.db().ledger.player_id().expect("player");
    let _ = post_cmd(&mut sb, Command::EnableSandboxMode)?;
    sb.session_mut().life_over = true;
    let alive_err = post_cmd(&mut sb, Command::FinalizeSandboxDeath)?;
    assert!(
        matches!(alive_err, Reply::Error { ref error } if error.code == "host_alive"),
        "must refuse living host even when life_over==true: {alive_err:?}"
    );
    let _ = sb.db_mut().set_person_alive(spid, false);
    sb.session_mut().season_time_used = 0.5;
    let fin = post_cmd(&mut sb, Command::FinalizeSandboxDeath)?;
    assert!(matches!(fin, Reply::ActionAck { .. }), "finalize: {fin:?}");
    assert_eq!(
        sb.db()
            .people
            .get(spid)
            .and_then(|p| p.extras.get("prior_player"))
            .and_then(Value::as_bool),
        Some(true)
    );
    assert!((sb.session().season_time_used - 0.0).abs() < 1e-9);
    let detached_err = post_cmd(&mut sb, Command::FinalizeSandboxDeath)?;
    assert!(
        matches!(detached_err, Reply::Error { ref error } if error.code == "no_player"),
        "expected no_player when detached: {detached_err:?}"
    );
    Ok(())
}

/// `RC14-5B-30` (P2): `NewGame` carries forward `karma`, `past_ties`, non-place codex `knowledge`,
/// and `achievements_unlocked` while discarding old world-local state.
#[test]
fn rc14_5b_30_new_game_carryover_profile_preserves_meta_progress() -> TestRes {
    let mut host = load_y200_host(false)?;
    host.session_mut().karma = 777;
    host.session_mut().past_ties = vec![json!({"name": "Old Master", "kind": "su_do"})];
    host.session_mut()
        .knowledge
        .insert("recipes".to_owned(), json!(["tuc_khi_dan"]));
    host.session_mut().knowledge.insert(
        "achievements_unlocked".to_owned(),
        json!(["first_breakthrough"]),
    );

    let ng = post_cmd(
        &mut host,
        Command::NewGame {
            seed: U64Str::from_u64(3030),
            name: "Reincarnated".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: None,
            birth_mode: None,
            tribulation_enabled: None,
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    assert!(matches!(ng, Reply::WorldSummary(_)));
    // RC16-5B-04: per-world karma & past_ties reset on NewGame; clean account codex/achievements carry over.
    assert_ne!(host.session().karma, 777);
    assert!(host.session().past_ties.is_empty());
    assert!(host.session().knowledge.contains_key("recipes"));
    assert!(
        host.session()
            .knowledge
            .contains_key("achievements_unlocked")
    );
    Ok(())
}

/// `RC14-5C-37` / `RC16-5B-09` (`IC-W16-M3-INT-01`): `detect_blocker` aligns with canonical oracle
/// modal priority `[life_over, perk, way_glimpse, tribulation, event, mercy, auction]`.
#[test]
fn rc14_5c_37_detect_blocker_matches_canonical_modal_priority() -> TestRes {
    let mut host = load_y200_host(false)?;
    host.session_mut().pending_perk_offer = vec![json!({"id": "p1"})];
    host.session_mut().pending_way_glimpse = json!({"way_id": "w1"});
    host.session_mut().pending_event = json!({"id": "ev_test", "choices": [{"id": "c1"}]});
    let out = host.step_with_observer(false, "cultivate", None);
    assert_eq!(
        out.blocker.as_ref().map(|b| b.kind.as_str()),
        Some("perk"),
        "IC-W16-M3-INT-01: pending_perk_offer must outrank pending_way_glimpse and pending_event"
    );
    let _ = post_view(&mut host, ViewReq::PendingModal)?;
    Ok(())
}

fn blank_report() -> SeedSoakReport {
    SeedSoakReport {
        seed: 1,
        seasons: 800,
        living_end: 3_000,
        living_ht_end: 5,
        living_na_end: 40,
        living_by_realm_end: [1_500, 900, 300, 40, 5],
        max_abs_ledger_gap: 0.0,
        audit_violations: 0,
        relationship_violations: 0,
        pool_min_cover_seasons: 5.0,
        pool_below_2s_dips: 0,
        pool_cover_sampled: true,
        ht_turnover: 3,
        dynamic_eras_total: 4,
        dynamic_eras_distinct: 4,
        dynamic_eras_post_1350: 2,
        era_short_lt_30y: 0,
        era_over_75y: 0,
        great_power_shifts: 3,
        max_great_sects: 6,
        permanent_ruins: 3,
        annual_series_compressed_bytes: 1_024,
        annual_series_points: 200,
        arc_timeout_pct: 0.0,
        arc_count_seen: 10,
        cast_distinct_kinds_p50: 8.0,
        cast_distinct_kinds_mean: 8.0,
        memories_p50: 10.0,
        memories_mean: 10.0,
        all_cast_p50_yr: 4.5,
        all_cast_p95_yr: 10.0,
        watched_cast_p50_yr: 4.5,
        watched_cast_p95_yr: 10.0,
        auto_pause_windows: vec![20, 20, 20, 20],
        auto_pause_total: 80,
        headline_entropy: 0.95,
        headline_h_headline: 0.95,
        headline_h_stem: 0.95,
        exact_dup_ratio: 0.0,
        top10_stem_ratio: 0.02,
        headline_entropy_vi: 0.95,
        headline_h_headline_vi: 0.95,
        headline_h_stem_vi: 0.95,
        exact_dup_ratio_vi: 0.0,
        top10_stem_ratio_vi: 0.02,
        macro_headline_count: 100,
        war_decl_repeat_max: 1,
        war_ended_in_top50: true,
        save_utf8_mib: 5.0,
        max_checkpoint_utf8_mib: 5.0,
        save_ttd2_mib: 1.0,
        save_gzip_est_mib: 1.0,
        save_load_s: 0.1,
        ratings_batches_run: 10,
        ratings_fighters_rated: 50,
        ratings_errors: 0,
        headline_distinct_stems_en: 300,
        headline_distinct_stems_vi: 300,
        ratings_digest: String::new(),
        last_ttd2_bytes: 1_024,
        checks: BTreeMap::new(),
        final_sim_hash: "0".to_owned(),
    }
}

/// `RC14-5B-01` (P0): `compute_arc_timeout_pct` computes timeout rate strictly over closed arcs
/// (`RESOLVED`/`FALLBACK_RESOLVED`) in `w_npc_arcs["arcs"]`, never `w_npc_arcs["active"]`.
#[test]
fn rc14_5b_01_arc_timeout_pct_strictly_over_closed_arcs() {
    let mut db = WorldDb::new();
    let mut active = Vec::new();
    for i in 0..5 {
        active.push(json!({ "arc_id": format!("act_{i}"), "state": "STAGE_ACTIVE" }));
    }
    let mut arcs = Vec::new();
    for i in 0..4 {
        // `RC15-5B-07`: only `fallback_reason == "timeout"` counts as a timeout closure.
        arcs.push(json!({
            "arc_id": format!("to_{i}"),
            "state": "FALLBACK_RESOLVED",
            "fallback_reason": "timeout"
        }));
    }
    for i in 0..6 {
        arcs.push(json!({ "arc_id": format!("ok_{i}"), "state": "RESOLVED" }));
    }
    arcs.push(json!({
        "arc_id": "to_0",
        "state": "FALLBACK_RESOLVED",
        "fallback_reason": "timeout"
    }));
    arcs.push(json!({ "arc_id": "act_in_arcs", "state": "STAGE_ACTIVE" }));
    let mut m = OrdMap::new();
    m.insert("active".to_owned(), Value::Array(active));
    m.insert("arcs".to_owned(), Value::Array(arcs));
    db.world.w_npc_arcs = Some(m);

    let (pct, closed) = compute_arc_timeout_pct(&db);
    assert_eq!(closed, 10);
    assert!((pct.expect("pct") - 40.0).abs() < 1e-9);
    let mut rep = blank_report();
    rep.arc_timeout_pct = pct.expect("pct");
    rep.arc_count_seen = closed;
    let checks = evaluate_35_checks(&rep, true, true);
    assert_eq!(checks.get("pass_arc_timeout_lt_10pct"), Some(&false));

    let mut resolved_only = Vec::new();
    for i in 0..10 {
        resolved_only.push(json!({ "arc_id": format!("r_{i}"), "state": "RESOLVED" }));
    }
    if let Some(map) = db.world.w_npc_arcs.as_mut() {
        map.insert("active".to_owned(), Value::Array(Vec::new()));
        map.insert("arcs".to_owned(), Value::Array(resolved_only));
    }
    let (pct2, closed2) = compute_arc_timeout_pct(&db);
    assert_eq!(closed2, 10);
    assert!((pct2.expect("pct2") - 0.0).abs() < 1e-9);
    let mut rep2 = blank_report();
    rep2.arc_timeout_pct = pct2.expect("pct2");
    rep2.arc_count_seen = closed2;
    let checks2 = evaluate_35_checks(&rep2, true, true);
    assert_eq!(checks2.get("pass_arc_timeout_lt_10pct"), Some(&true));
}

/// `RC14-5B-21` (P2) & `RC14-5B-22` (P2): `compute_headline_stats` emits all 3 oracle entropy
/// metrics (`h_headline`, `h_stem`, `h_stem_evenness`) and `pass_target_band` rejects any window
/// outside `[12, 28]` even when the mean is `20.0`.
#[test]
fn rc14_5b_21_22_soak_headline_entropy_and_strict_target_band() {
    let repetitive: Vec<String> = (0..20)
        .map(|i| format!("Elder Zhang struck foe number {i}"))
        .collect();
    let st = compute_headline_stats(&repetitive);
    assert!(st.h_headline > 0.99);
    assert!(st.h_stem < 0.01);
    assert_eq!(st.distinct_stems, 1);

    let mut rep = blank_report();
    rep.headline_entropy = st.h_stem_evenness;
    rep.headline_h_headline = st.h_headline;
    rep.headline_h_stem = st.h_stem;
    rep.headline_entropy_vi = 1.0;
    rep.headline_h_headline_vi = 1.0;
    rep.headline_h_stem_vi = 1.0;
    rep.headline_distinct_stems_en = 300;
    rep.headline_distinct_stems_vi = 300;
    rep.auto_pause_windows = vec![10, 30];
    let checks = evaluate_35_checks(&rep, true, true);
    assert_eq!(checks.get("pass_entropy_ge_0_85"), Some(&false));
    assert_eq!(checks.get("pass_per_50y_band_12_28"), Some(&false));
    assert_eq!(checks.get("pass_target_band"), Some(&false));
}
