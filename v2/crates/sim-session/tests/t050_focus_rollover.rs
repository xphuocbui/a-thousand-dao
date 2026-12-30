//! `T-050` regression tests: opt-in next-season focus rollover past the `>=50%` focus-yield
//! cliff / `spent > 1e-9` full-season gate for crafting (`RefiningOp`) and turn verbs / retreat
//! (`RunTurnVerb`), preserving default refusal parity, deterministic turn order, and exact
//! energy/money conservation.

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{Command, Reply, TurnVerb, WireRequest};
use sim_core::{GodotPcg32, IdKey, ItemId, OrdMap, PersonId, PlaceId};
use sim_data::records_entities::SkillEntryRecord;
use sim_data::{FsAssetSource, GameData, ItemRecord, MarketRecord, PersonRecord, PlaceRecord};
use sim_session::SimHost;
use sim_session::actions::ActionCtx;
use sim_session::actions::refining::{RefiningArgs, handle_refining_op};
use sim_session::actions::turn_cult::{
    FOCUS_ROLLOVER_EXTRA_KEY, FOCUS_ROLLOVER_ONCE_KEY, FOCUS_ROLLOVER_PREF_KEY,
    FocusBudgetDecision, evaluate_focus_rollover, set_focus_rollover_opt_in,
};
use sim_state::{Holder, MarketKey, MoneyCause, SessionState, WorldDb};

#[cfg(test)]
fn must_ok<T, E: std::fmt::Debug>(r: Result<T, E>, msg: &str) -> T {
    match r {
        Ok(v) => v,
        Err(e) => panic!("{msg}: {e:?}"),
    }
}

#[cfg(test)]
fn must_some<T>(o: Option<T>, msg: &str) -> T {
    match o {
        Some(v) => v,
        None => panic!("{msg}"),
    }
}

fn load_gd() -> Arc<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    Arc::new(must_ok(
        GameData::load(&FsAssetSource::new(dir, None)),
        "load GameData",
    ))
}

fn send_cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let bytes = must_ok(serde_json::to_vec(&req), "serialize cmd");
    must_ok(serde_json::from_slice(&host.post(&bytes)), "decode reply")
}

fn run_verb(host: &mut SimHost, verb: TurnVerb, count: u32, target_id: Option<&str>) -> Reply {
    send_cmd(
        host,
        Command::RunTurnVerb {
            verb,
            count,
            target_id: target_id.map(str::to_owned),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )
}

fn custom_forge_cmd(tier: u32, mats: &[&str]) -> Command {
    Command::RefiningOp {
        op: "custom_forge".to_owned(),
        item_id: None,
        recipe_id: Some("phi_kiem".to_owned()),
        tier: Some(tier),
        material_ids: mats.iter().map(|s| (*s).to_owned()).collect(),
        extra_key: None,
        variant_elem: None,
        bound: None,
    }
}

fn named_forge_cmd(tpl: &str, tier: u32, mats: &[&str]) -> Command {
    Command::RefiningOp {
        op: "named_forge".to_owned(),
        item_id: None,
        recipe_id: Some(tpl.to_owned()),
        tier: Some(tier),
        material_ids: mats.iter().map(|s| (*s).to_owned()).collect(),
        extra_key: None,
        variant_elem: None,
        bound: None,
    }
}

fn make_base_db(
    season_start: u32,
    stones: f64,
    with_bounty: bool,
    spent: f64,
    extra_fn: impl FnOnce(&mut PersonRecord),
) -> WorldDb {
    let _ = season_start;
    let mut db = WorldDb::default();
    db.upsert_place(
        must_some(PlaceId::from_raw(1), "pl1"),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Kiln Peak".to_owned(),
            kind: Some("town".to_owned()),
            market: Some(true),
            bounties: with_bounty.then_some(true),
            sect_id: with_bounty.then(|| "s1".to_owned()),
            qi: Some(json!({ "layer1": { "p1": {
                "earth_fire_furnace": { "level": 4 },
                "talisman_altar": { "level": 4 }
            } } })),
            ..PlaceRecord::default()
        },
    );
    if with_bounty {
        db.markets.insert(
            "mk:s1".to_owned(),
            MarketRecord {
                id: "mk:s1".to_owned(),
                fields: OrdMap::new(),
            },
        );
        let _ = db.ledger.mint(
            &Holder::Pool(MarketKey("s1".to_owned())),
            50_000.0,
            &MoneyCause::Custom("test_pool".to_owned()),
        );
    }
    let pid = must_some(PersonId::from_raw(1), "p1");
    let mut skills = OrdMap::new();
    skills.insert(
        "luyen_khi".to_owned(),
        SkillEntryRecord { level: 7, xp: 0.0 },
    );
    skills.insert("phu_luc".to_owned(), SkillEntryRecord { level: 9, xp: 0.0 });
    let mut person = PersonRecord {
        id: "p1".to_owned(),
        name: "Focus Tester".to_owned(),
        alive: true,
        is_player: true,
        age: 35.0,
        realm_index: 3,
        stage: 1,
        vitality: 1.0,
        tu_vi: 10.0,
        location_id: Some("l1".to_owned()),
        home_id: Some("l1".to_owned()),
        skills: Some(skills),
        season_time_used: Some(spent),
        known_blueprints: vec![json!("blade-sword-intent-jade")],
        linh_can: Some(json!({
            "elements": { "kim": 80.0, "hoa": 80.0, "thuy": 80.0, "moc": 60.0, "tho": 60.0 }
        })),
        ..PersonRecord::default()
    };
    extra_fn(&mut person);
    db.upsert_person(pid, person);
    db.switch_player(Some(pid));
    if stones > 0.0 {
        let _ = db.ledger.mint(
            &Holder::Player,
            stones,
            &MoneyCause::Custom("test_seed".to_owned()),
        );
    }
    for (raw, tpl, rarity, val, qty) in [
        (20_u32, "han_ngoc", 3_i64, 500.0_f64, 10.0_f64),
        (21_u32, "xich_dong", 3_i64, 500.0_f64, 10.0_f64),
    ] {
        let iid = must_some(ItemId::from_raw(raw), "mat");
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                template_id: Some(tpl.to_owned()),
                name: Some(tpl.to_owned()),
                kind: Some("material".to_owned()),
                owner_id: Some("p1".to_owned()),
                rarity: Some(rarity),
                value: Some(val),
                qty: Some(qty),
                ..ItemRecord::default()
            },
        );
    }
    db
}

fn make_host(
    gd: Arc<GameData>,
    seed: u64,
    season: u32,
    stones: f64,
    with_bounty: bool,
    spent: f64,
    extra_fn: impl FnOnce(&mut PersonRecord),
) -> (SimHost, PersonId) {
    let year = 1200;
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    let db = make_base_db(season, stones, with_bounty, spent, extra_fn);
    host.install_world_state(year, season, seed, seed, db, false);
    host.session_mut().season_time_used = spent;
    // `state_hash()` returns the cached hash computed during `install_world_state`;
    // trigger a 0-mutation unknown-op error so the cached hash reflects `spent`.
    let _ = send_cmd(
        &mut host,
        Command::RefiningOp {
            op: "__sync_hash".to_owned(),
            item_id: None,
            recipe_id: None,
            tier: None,
            material_ids: Vec::new(),
            extra_key: None,
            variant_elem: None,
            bound: None,
        },
    );
    let pid = must_some(PersonId::from_raw(1), "p1");
    (host, pid)
}

fn assert_err_code(reply: &Reply, code: &str, ctx: &str) {
    assert!(
        matches!(reply, Reply::Error { error } if error.code == code),
        "{ctx}: expected error '{code}', got {reply:?}"
    );
}

#[test]
fn evaluate_focus_rollover_covers_cliff_and_opt_in_states() {
    assert_eq!(
        evaluate_focus_rollover(0.0, 1.0, false),
        FocusBudgetDecision::Fits { next_used: 1.0 }
    );
    assert_eq!(
        evaluate_focus_rollover(0.5, 0.5, false),
        FocusBudgetDecision::Fits { next_used: 1.0 }
    );
    assert_eq!(
        evaluate_focus_rollover(0.5, 1.0, false),
        FocusBudgetDecision::Refuse {
            remaining_fraction: 0.5
        }
    );
    assert_eq!(
        evaluate_focus_rollover(0.6, 1.0, false),
        FocusBudgetDecision::Refuse {
            remaining_fraction: 0.4
        }
    );
    match evaluate_focus_rollover(0.6, 1.0, true) {
        FocusBudgetDecision::RollNextSeason { remaining_fraction } => {
            assert!((remaining_fraction - 0.4).abs() < 1e-9);
        }
        other => panic!("expected RollNextSeason, got {other:?}"),
    }
    for bad in [f64::NAN, f64::INFINITY, f64::NEG_INFINITY] {
        assert_eq!(
            evaluate_focus_rollover(bad, 1.0, false),
            FocusBudgetDecision::Refuse {
                remaining_fraction: 0.0
            },
            "non-finite spent ({bad}) must fail closed to Refuse when opt_in=false"
        );
        assert_eq!(
            evaluate_focus_rollover(bad, 1.0, true),
            FocusBudgetDecision::RollNextSeason {
                remaining_fraction: 0.0
            },
            "non-finite spent ({bad}) must fail closed to RollNextSeason when opt_in=true"
        );
    }
}

#[test]
fn default_refusal_parity_at_and_past_50pct_focus_cliff() {
    let gd = load_gd();
    for spent in [0.5_f64, 0.6_f64, 1.0_f64] {
        let (mut host, pid) = make_host(Arc::clone(&gd), 501, 1, 50_000.0, true, spent, |_| {});
        let hash0 = host.state_hash();
        let lt0 = host.db().ledger.balance(&Holder::Player);
        let yr0 = host.session().year;
        let sea0 = host.session().season;
        let mat0 = host
            .db()
            .items
            .get(must_some(ItemId::from_raw(20), "i20"))
            .and_then(|i| i.qty);

        assert_err_code(
            &run_verb(&mut host, TurnVerb::Mission, 1, None),
            "season_spent",
            "default mission refusal",
        );
        assert_err_code(
            &run_verb(&mut host, TurnVerb::ClosedDoor, 1, None),
            "season_spent",
            "default closed_door refusal",
        );
        assert_err_code(
            &run_verb(&mut host, TurnVerb::Explore, 1, None),
            "season_spent",
            "default explore refusal",
        );
        assert_err_code(
            &send_cmd(&mut host, custom_forge_cmd(1, &["i20", "i21"])),
            "season_spent",
            "default custom_forge refusal",
        );
        assert_err_code(
            &send_cmd(
                &mut host,
                named_forge_cmd("blade-sword-intent-jade", 2, &["i20", "i21"]),
            ),
            "season_spent",
            "default named_forge refusal",
        );

        assert_eq!(host.session().year, yr0, "year must not advance on refusal");
        assert_eq!(
            host.session().season,
            sea0,
            "season must not advance on refusal"
        );
        assert_eq!(
            host.db().people.get(pid).and_then(|p| p.season_time_used),
            Some(spent),
            "season_time_used must stay unchanged on refusal"
        );
        assert!(
            (host.db().ledger.balance(&Holder::Player) - lt0).abs() < 1e-9,
            "ledger must not change on refusal"
        );
        assert_eq!(
            host.db()
                .items
                .get(must_some(ItemId::from_raw(20), "i20"))
                .and_then(|i| i.qty),
            mat0,
            "materials must not be consumed on refusal"
        );
        assert_eq!(host.state_hash(), hash0, "state_hash must stay identical");
    }
}

#[test]
fn opt_in_mission_and_retreat_rollover_match_manual_pass_season_bit_for_bit() {
    let gd = load_gd();
    for (verb, label) in [
        (TurnVerb::Mission, "mission"),
        (TurnVerb::ClosedDoor, "closed_door"),
    ] {
        // Host A: manual PassSeason (consumes remaining 0.4 via cultivate) then full-yield verb.
        let (mut host_a, pid) = make_host(Arc::clone(&gd), 502, 1, 10_000.0, true, 0.6, |_| {});
        let rep_pass = send_cmd(
            &mut host_a,
            Command::PassSeason {
                observer_only: false,
            },
        );
        assert!(
            matches!(rep_pass, Reply::SeasonReport { .. }),
            "{label} manual PassSeason failed: {rep_pass:?}"
        );
        let rep_a = run_verb(&mut host_a, verb, 1, None);
        assert!(
            matches!(rep_a, Reply::SeasonReport { .. }),
            "{label} manual verb failed: {rep_a:?}"
        );

        // Host B: one-shot opt-in rollover directly on the verb at 0.6 spent.
        let (mut host_b, _) = make_host(Arc::clone(&gd), 502, 1, 10_000.0, true, 0.6, |p| {
            p.extras
                .insert(FOCUS_ROLLOVER_ONCE_KEY.to_owned(), Value::Bool(true));
        });
        let rep_b = run_verb(&mut host_b, verb, 1, None);
        assert!(
            matches!(rep_b, Reply::SeasonReport { .. }),
            "{label} opt-in rollover failed: {rep_b:?}"
        );

        assert_eq!(host_b.session().year, host_a.session().year);
        assert_eq!(
            host_b.session().season,
            3,
            "{label} should advance 2 seasons"
        );
        assert_eq!(host_b.session().season, host_a.session().season);
        assert!((host_b.session().season_time_used - 0.0).abs() < 1e-9);
        assert!(
            (host_b
                .db()
                .people
                .get(pid)
                .unwrap_or_else(|| panic!("p1"))
                .tu_vi
                - host_a
                    .db()
                    .people
                    .get(pid)
                    .unwrap_or_else(|| panic!("p1"))
                    .tu_vi)
                .abs()
                < 1e-9,
            "{label} tu_vi must conserve exact 0.4 + 1.0 time"
        );
        assert!(
            (host_b.db().ledger.balance(&Holder::Player)
                - host_a.db().ledger.balance(&Holder::Player))
            .abs()
                < 1e-9,
            "{label} ledger must match manual pass+verb"
        );
        assert_eq!(
            host_b.state_hash(),
            host_a.state_hash(),
            "{label} opt-in rollover must be bit-for-bit deterministic"
        );
        assert!(
            host_b
                .db()
                .people
                .get(pid)
                .is_some_and(|p| !p.extras.contains_key(FOCUS_ROLLOVER_ONCE_KEY)),
            "{label} one-shot flag must be consumed after rollover"
        );
        assert!(host_b.db().ledger_gap().abs() < 1e-6);

        // One-shot consumed -> subsequent spent=0.6 call refuses cleanly again
        // (clear any event modal opened during the 2-season run so we isolate `season_spent`).
        host_b.session_mut().pending_event = Value::Null;
        if let Some(p) = host_b.db_mut().people.get_mut(pid) {
            p.season_time_used = Some(0.6);
        }
        host_b.session_mut().season_time_used = 0.6;
        assert_err_code(
            &run_verb(&mut host_b, verb, 1, None),
            "season_spent",
            "post-consumption refusal",
        );
    }
}

#[test]
fn opt_in_refining_custom_and_named_forge_rollover_matches_manual_pass_season() {
    let gd = load_gd();
    for (cmd, label) in [
        (custom_forge_cmd(1, &["i20", "i21"]), "custom_forge"),
        (
            named_forge_cmd("blade-sword-intent-jade", 2, &["i20", "i21"]),
            "named_forge",
        ),
    ] {
        let (mut host_a, pid) = make_host(Arc::clone(&gd), 503, 0, 50_000.0, false, 0.6, |_| {});
        assert!(matches!(
            send_cmd(
                &mut host_a,
                Command::PassSeason {
                    observer_only: false
                }
            ),
            Reply::SeasonReport { .. }
        ));
        let rep_a = send_cmd(&mut host_a, cmd.clone());
        assert!(
            matches!(rep_a, Reply::ActionAck { .. }),
            "{label} manual forge failed: {rep_a:?}"
        );

        let (mut host_b, _) = make_host(Arc::clone(&gd), 503, 0, 50_000.0, false, 0.6, |p| {
            p.extras
                .insert(FOCUS_ROLLOVER_ONCE_KEY.to_owned(), Value::Bool(true));
        });
        let rep_b = send_cmd(&mut host_b, cmd.clone());
        assert!(
            matches!(rep_b, Reply::ActionAck { .. }),
            "{label} opt-in rollover forge failed: {rep_b:?}"
        );

        assert_eq!(host_b.session().year, host_a.session().year);
        assert_eq!(host_b.session().season, 1);
        assert_eq!(host_b.session().season, host_a.session().season);
        assert!(
            (host_b.session().season_time_used - 1.0).abs() < 1e-9,
            "{label} should consume full season budget in rolled season"
        );
        assert_eq!(
            host_b.db().people.get(pid).and_then(|p| p.season_time_used),
            Some(1.0)
        );
        assert!(
            (host_b.db().ledger.balance(&Holder::Player)
                - host_a.db().ledger.balance(&Holder::Player))
            .abs()
                < 1e-9,
            "{label} must debit exact same LT with zero double-spending"
        );
        assert_eq!(
            host_b.db().items.len(),
            host_a.db().items.len(),
            "{label} item count must match"
        );
        assert!(host_b.db().ledger_gap().abs() < 1e-6);
        assert_eq!(
            host_b.state_hash(),
            host_a.state_hash(),
            "{label} opt-in rollover must match manual PassSeason + forge bit-for-bit"
        );
        assert!(
            host_b
                .db()
                .people
                .get(pid)
                .is_some_and(|p| !p.extras.contains_key(FOCUS_ROLLOVER_ONCE_KEY)),
            "{label} one-shot rollover flag must be consumed"
        );
    }

    // Persistent session opt-in remains enabled across rollover and succeeds at full yield.
    let (mut host_p, _) = make_host(Arc::clone(&gd), 503, 0, 50_000.0, false, 0.6, |_| {});
    host_p
        .session_mut()
        .retreat_wake_prefs
        .insert(FOCUS_ROLLOVER_PREF_KEY.to_owned(), true);
    assert!(matches!(
        send_cmd(&mut host_p, custom_forge_cmd(1, &["i20", "i21"])),
        Reply::ActionAck { .. }
    ));
    assert_eq!(host_p.session().season, 1);
    assert_eq!(
        host_p
            .session()
            .retreat_wake_prefs
            .get(FOCUS_ROLLOVER_PREF_KEY)
            .copied(),
        Some(true)
    );
    assert!(host_p.db().ledger_gap().abs() < 1e-6);
}

#[test]
fn opt_in_preflight_refuses_invalid_actions_without_wasting_season() {
    let gd = load_gd();
    let (mut host, pid) = make_host(Arc::clone(&gd), 504, 1, 0.0, true, 0.6, |p| {
        p.extras
            .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), Value::Bool(true));
    });
    let hash0 = host.state_hash();

    assert_err_code(
        &run_verb(&mut host, TurnVerb::Travel, 1, Some("l9999")),
        "invalid_place",
        "invalid travel destination",
    );
    assert_err_code(
        &run_verb(&mut host, TurnVerb::RetreatUntilRipe, 1, Some("__bogus")),
        "unknown_recipe",
        "invalid retreat recipe",
    );
    assert_err_code(
        &run_verb(&mut host, TurnVerb::DrawTalisman, 1, Some("__nope")),
        "unknown_talisman",
        "invalid talisman",
    );
    assert_err_code(
        &send_cmd(&mut host, custom_forge_cmd(1, &["i20", "i21"])),
        "insufficient_stones",
        "forge with 0 LT must not roll season",
    );
    assert_err_code(
        &send_cmd(&mut host, custom_forge_cmd(1, &["i999"])),
        "invalid_material",
        "forge with missing material must not roll season",
    );

    assert_eq!(host.session().year, 1200);
    assert_eq!(host.session().season, 1);
    assert_eq!(
        host.db().people.get(pid).and_then(|p| p.season_time_used),
        Some(0.6)
    );
    assert_eq!(host.state_hash(), hash0);
}

#[test]
fn direct_refining_action_ctx_never_grants_free_time_reset() {
    let gd = load_gd();
    let mut db = make_base_db(0, 50_000.0, false, 0.6, |_| {});
    let mut session = SessionState {
        player_id: "p1".to_owned(),
        season_time_used: 0.6,
        ..SessionState::default()
    };
    let mut rng = GodotPcg32::from_seed(77);
    let mut obs = false;
    let mut preset = String::new();
    let mut ov = BTreeMap::new();
    let mut watched = OrdMap::new();
    let mut pinned = Vec::new();
    let mut active_diag = String::new();
    let mut ctx = ActionCtx {
        year: 1200,
        season: 0,
        seed: 77,
        locale: "en",
        rng: &mut rng,
        session: &mut session,
        db: &mut db,
        game_data: Some(&gd),
        template_lib: None,
        dao_graph: None,
        mastery_idx: None,
        way_catalog: None,
        observer_mode: &mut obs,
        storyteller_preset: &mut preset,
        storyteller_overrides: &mut ov,
        watched_targets: &mut watched,
        pinned_replays: &mut pinned,
        active_diagram_preset: &mut active_diag,
        known_replay_ids: Vec::new(),
        claims: None,
    };

    assert!(matches!(
        set_focus_rollover_opt_in(true, &mut ctx),
        Reply::ActionAck { .. }
    ));
    let mats = vec!["i20".to_owned(), "i21".to_owned()];
    let reply = handle_refining_op(
        &RefiningArgs {
            op: "custom_forge",
            item_id: None,
            recipe_id: Some("phi_kiem"),
            tier: Some(1),
            material_ids: &mats,
            extra_key: None,
            variant_elem: None,
            bound: None,
        },
        &mut ctx,
    );
    assert_err_code(
        &reply,
        "focus_rollover_required",
        "direct ActionCtx call with opt-in must refuse without mutating season_time_used",
    );
    assert!((ctx.session.season_time_used - 0.6).abs() < 1e-9);
    assert_eq!(
        ctx.db
            .people
            .get(must_some(PersonId::from_raw(1), "p1"))
            .and_then(|p| p.season_time_used),
        Some(0.6)
    );
}

#[test]
fn opt_in_mission_cap_blocks_mid_year_rollover_but_allows_winter_to_spring_reset() {
    let gd = load_gd();
    let max_per_year = gd
        .session_actions
        .sections
        .get("mission")
        .and_then(|s| s.get("max_per_year"))
        .and_then(sim_data::DataVal::as_i64)
        .unwrap_or(4);

    // Mid-year (Spring, season=0): cap won't reset in Summer -> refuse without rolling.
    let (mut mid_host, _) = make_host(Arc::clone(&gd), 505, 0, 10_000.0, true, 0.6, |p| {
        p.extras
            .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), Value::Bool(true));
        p.extras.insert("mission_year".to_owned(), json!(1200));
        p.extras
            .insert("mission_count_year".to_owned(), json!(max_per_year));
    });
    assert_err_code(
        &run_verb(&mut mid_host, TurnVerb::Mission, 1, None),
        "mission_cap_reached",
        "mid-year mission cap must not waste season",
    );
    assert_eq!(mid_host.session().year, 1200);
    assert_eq!(mid_host.session().season, 0);

    // Winter (season=3): rolling advances to Spring of 1201, resetting mission cap -> succeeds
    // (or pauses cleanly at Spring 1201 if an event modal interrupts the rollover season).
    let (mut win_host, _) = make_host(Arc::clone(&gd), 505, 3, 10_000.0, true, 0.6, |p| {
        p.extras
            .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), Value::Bool(true));
        p.extras.insert("mission_year".to_owned(), json!(1200));
        p.extras
            .insert("mission_count_year".to_owned(), json!(max_per_year));
    });
    let rep = run_verb(&mut win_host, TurnVerb::Mission, 1, None);
    match rep {
        Reply::SeasonReport {
            blocker: Some(_), ..
        } => {
            assert_eq!(win_host.session().year, 1201);
            assert_eq!(win_host.session().season, 0);
        }
        Reply::SeasonReport { blocker: None, .. } => {
            assert_eq!(win_host.session().year, 1201);
            assert_eq!(win_host.session().season, 1);
            assert_eq!(
                win_host
                    .db()
                    .people
                    .get(must_some(PersonId::from_raw(1), "p1"))
                    .and_then(|p| p.extras.get("mission_count_year"))
                    .and_then(Value::as_i64),
                Some(1)
            );
        }
        other => panic!("winter->spring mission rollover unexpected reply: {other:?}"),
    }
    assert!(win_host.db().ledger_gap().abs() < 1e-6);
}

fn world_misc_rollover(host: &mut SimHost, target_id: Option<&str>, flag: Option<bool>) -> Reply {
    send_cmd(
        host,
        Command::WorldMiscOp {
            op: "set_focus_rollover_opt_in".to_owned(),
            target_id: target_id.map(str::to_owned),
            aux_id: None,
            flag,
            use_treasury_copay: false,
        },
    )
}

fn sync_hash_probe(host: &mut SimHost) -> u64 {
    let _ = send_cmd(
        host,
        Command::RefiningOp {
            op: "__sync_hash".to_owned(),
            item_id: None,
            recipe_id: None,
            tier: None,
            material_ids: Vec::new(),
            extra_key: None,
            variant_elem: None,
            bound: None,
        },
    );
    host.state_hash()
}

fn add_artifact(
    host: &mut SimHost,
    raw: u32,
    tier: i64,
    grade: i64,
    affixes: Option<Value>,
    arts: Option<Value>,
) {
    let iid = must_some(ItemId::from_raw(raw), "art");
    host.db_mut().upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            template_id: Some("phi_kiem".to_owned()),
            base: Some("phi_kiem".to_owned()),
            name: Some("Test Blade".to_owned()),
            kind: Some("artifact".to_owned()),
            owner_id: Some("p1".to_owned()),
            element: Some("kim".to_owned()),
            tier: Some(tier),
            grade: Some(grade),
            rarity: Some(grade + 1),
            attack: Some(25.0),
            defense: Some(5.0),
            affixes,
            arts,
            qty: Some(1.0),
            value: Some(200.0),
            ..ItemRecord::default()
        },
    );
}

#[test]
fn t050_rollover_early_exit_refreshes_cached_sim_hash() {
    let gd = load_gd();
    let herb_key = gd
        .items_herbs
        .herbs
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| panic!("at least one herb"));

    // (a) RunTurnVerb::RetreatUntilRipe where a matching herb ripens during rollover.
    let (mut h_herb, pid) = make_host(Arc::clone(&gd), 601, 1, 50_000.0, false, 0.6, |p| {
        p.extras
            .insert(FOCUS_ROLLOVER_ONCE_KEY.to_owned(), Value::Bool(true));
    });
    let hid = must_some(ItemId::from_raw(80), "i80");
    let mature = gd
        .items_herbs
        .herbs
        .get_by_key(&herb_key)
        .map_or(10.0, |h| h.mature_years.max(1.0));
    h_herb.db_mut().upsert_item(
        hid,
        ItemRecord {
            id: hid.to_string(),
            template_id: Some(herb_key.clone()),
            name: Some(herb_key.clone()),
            kind: Some("herb".to_owned()),
            owner_id: Some("p1".to_owned()),
            plot: Some(json!(0)),
            age: Some(mature - 0.05),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let _ = sync_hash_probe(&mut h_herb);
    let rep_a = run_verb(&mut h_herb, TurnVerb::RetreatUntilRipe, 1, Some(&herb_key));
    let reply_hash_a = match rep_a {
        Reply::SeasonReport { state_hash, .. } => {
            must_ok(state_hash.to_u64(), "valid state_hash u64")
        }
        other => panic!("expected SeasonReport on rollover early-exit, got {other:?}"),
    };
    assert!(
        h_herb
            .db()
            .people
            .get(pid)
            .is_some_and(|p| !p.extras.contains_key(FOCUS_ROLLOVER_ONCE_KEY)),
        "one-shot key must be consumed on early exit"
    );
    let true_hash_a = sync_hash_probe(&mut h_herb);
    assert_eq!(
        reply_hash_a, true_hash_a,
        "RunTurnVerb rollover early-exit returned stale state_hash"
    );

    // (b) RefiningOp where player dies of old age during rollover season.
    let (mut h_die, pid) = make_host(Arc::clone(&gd), 602, 1, 50_000.0, false, 0.6, |p| {
        p.extras
            .insert(FOCUS_ROLLOVER_ONCE_KEY.to_owned(), Value::Bool(true));
        p.age = 50_000.0;
    });
    let _ = sync_hash_probe(&mut h_die);
    let rep_b = send_cmd(&mut h_die, custom_forge_cmd(1, &["i20", "i21"]));
    let reply_hash_b = match rep_b {
        Reply::SeasonReport { state_hash, .. } => {
            must_ok(state_hash.to_u64(), "valid state_hash u64")
        }
        other => panic!("expected SeasonReport on rollover death, got {other:?}"),
    };
    assert!(
        h_die
            .db()
            .people
            .get(pid)
            .is_some_and(|p| !p.extras.contains_key(FOCUS_ROLLOVER_ONCE_KEY)),
        "one-shot key must be consumed on refining rollover death"
    );
    let true_hash_b = sync_hash_probe(&mut h_die);
    assert_eq!(
        reply_hash_b, true_hash_b,
        "RefiningOp rollover early-exit returned stale state_hash"
    );
}

#[test]
fn t050_draw_talisman_preflight_blocks_invalid_draws_without_burning_season() {
    let gd = load_gd();
    let tpl = gd
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| {
            t.fields
                .get("requires_pattern")
                .and_then(sim_data::DataVal::as_bool)
                != Some(true)
        })
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "hoa_cau".to_owned());
    let pat_tpl = gd
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| {
            t.fields
                .get("requires_pattern")
                .and_then(sim_data::DataVal::as_bool)
                == Some(true)
        })
        .map(|(_, k, _)| k.to_owned());

    let assert_no_roll = |mut host: SimHost,
                          target: &str,
                          mats: Option<Vec<String>>,
                          want_code: &str,
                          label: &str| {
        let hash0 = sync_hash_probe(&mut host);
        let lt0 = host.db().ledger.balance(&Holder::Player);
        let rep = send_cmd(
            &mut host,
            Command::RunTurnVerb {
                verb: TurnVerb::DrawTalisman,
                count: 1,
                target_id: Some(target.to_owned()),
                route_posture: None,
                travel_talismans: None,
                manual_material_ids: mats,
                catalyst_id: None,
            },
        );
        assert_err_code(&rep, want_code, label);
        assert_eq!(host.session().year, 1200, "{label}: year rolled");
        assert_eq!(host.session().season, 1, "{label}: season rolled");
        assert!(
            (host.session().season_time_used - 0.6).abs() < 1e-9,
            "{label}: spent changed"
        );
        assert!((host.db().ledger.balance(&Holder::Player) - lt0).abs() < 1e-9);
        assert_eq!(host.state_hash(), hash0, "{label}: hash drifted");
    };

    // (a) 0 LT -> insufficient_stones
    let (h_lt, _) = make_host(Arc::clone(&gd), 610, 1, 0.0, false, 0.6, |p| {
        p.extras
            .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), Value::Bool(true));
        p.known_talisman_patterns = vec![json!(tpl)];
    });
    assert_no_roll(h_lt, &tpl, None, "insufficient_stones", "0 LT draw");

    // (b) phu_luc skill 0 on high-tier -> skill_too_low
    let (h_sk, _) = make_host(Arc::clone(&gd), 611, 1, 50_000.0, false, 0.6, |p| {
        p.extras
            .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), Value::Bool(true));
        p.known_talisman_patterns = vec![json!(tpl)];
        if let Some(sk) = p.skills.as_mut() {
            sk.insert("phu_luc".to_owned(), SkillEntryRecord { level: 0, xp: 0.0 });
        }
    });
    assert_no_roll(
        h_sk,
        &format!("{tpl}:3"),
        None,
        "skill_too_low",
        "low skill draw",
    );

    // (c) missing required pattern -> unknown_pattern (if a pattern-gated talisman exists)
    if let Some(pt) = pat_tpl {
        let (h_pat, _) = make_host(Arc::clone(&gd), 612, 1, 50_000.0, false, 0.6, |p| {
            p.extras
                .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), Value::Bool(true));
            p.known_talisman_patterns.clear();
        });
        assert_no_roll(h_pat, &pt, None, "unknown_pattern", "missing pattern draw");
    }

    // (d) bogus manual_material_ids -> invalid_material
    let (h_mat, _) = make_host(Arc::clone(&gd), 613, 1, 50_000.0, false, 0.6, |p| {
        p.extras
            .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), Value::Bool(true));
        p.known_talisman_patterns = vec![json!(tpl)];
    });
    assert_no_roll(
        h_mat,
        &tpl,
        Some(vec!["i999".to_owned()]),
        "invalid_material",
        "bogus manual material draw",
    );

    // (e) full cargo -> cargo_full
    let (mut h_cg, _) = make_host(Arc::clone(&gd), 614, 1, 50_000.0, false, 0.6, |p| {
        p.extras
            .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), Value::Bool(true));
        p.known_talisman_patterns = vec![json!(tpl)];
    });
    let heavy_id = must_some(ItemId::from_raw(95), "i95");
    h_cg.db_mut().upsert_item(
        heavy_id,
        ItemRecord {
            id: heavy_id.to_string(),
            template_id: Some("han_ngoc".to_owned()),
            name: Some("Ballast".to_owned()),
            kind: Some("material".to_owned()),
            owner_id: Some("p1".to_owned()),
            rarity: Some(1),
            value: Some(1.0),
            qty: Some(10_000.0),
            ..ItemRecord::default()
        },
    );
    assert_no_roll(
        h_cg,
        &format!("{tpl}:0"),
        None,
        "cargo_full",
        "full cargo draw",
    );
}

#[test]
fn t050_wire_world_misc_op_toggles_focus_rollover_end_to_end() {
    let gd = load_gd();
    let (mut host, pid) = make_host(Arc::clone(&gd), 620, 0, 50_000.0, false, 0.6, |_| {});
    let h0 = sync_hash_probe(&mut host);

    // 1. Default refuses custom_forge with season_spent.
    assert_err_code(
        &send_cmd(&mut host, custom_forge_cmd(1, &["i20", "i21"])),
        "season_spent",
        "default refusal before wire opt-in",
    );

    // 2. Enable persistent rollover purely via WorldMiscOp wire command (works even w/ pending_event).
    host.session_mut().pending_event = json!({"id": "ev_test", "choices": []});
    let rep_on = world_misc_rollover(&mut host, None, Some(true));
    assert!(
        matches!(rep_on, Reply::ActionAck { .. }),
        "wire toggle failed: {rep_on:?}"
    );
    let h_on = match rep_on {
        Reply::ActionAck { state_hash, .. } => must_ok(state_hash.to_u64(), "u64"),
        _ => unreachable!(),
    };
    assert_ne!(h_on, h0, "opt-in toggle must update state_hash");
    host.session_mut().pending_event = Value::Null;

    // 3. custom_forge succeeds via rollover (season 0 -> 1).
    let rep_f = send_cmd(&mut host, custom_forge_cmd(1, &["i20", "i21"]));
    assert!(
        matches!(rep_f, Reply::ActionAck { .. }),
        "wire forge failed: {rep_f:?}"
    );
    assert_eq!(host.session().season, 1);

    // 4. Turn persistent off, enable one-shot via wire -> rolls once then refuses again.
    host.session_mut().pending_event = Value::Null;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.6);
    }
    host.session_mut().season_time_used = 0.6;
    assert!(matches!(
        world_misc_rollover(&mut host, None, Some(false)),
        Reply::ActionAck { .. }
    ));
    assert!(matches!(
        world_misc_rollover(&mut host, Some("once"), Some(true)),
        Reply::ActionAck { .. }
    ));
    let rep_once = send_cmd(&mut host, custom_forge_cmd(1, &["i20", "i21"]));
    assert!(
        matches!(
            rep_once,
            Reply::ActionAck { .. }
                | Reply::SeasonReport {
                    blocker: Some(_),
                    ..
                }
        ),
        "one-shot wire forge must roll into season 2: {rep_once:?}"
    );
    assert_eq!(host.session().season, 2);
    if let Reply::SeasonReport { state_hash, .. } = rep_once {
        assert_eq!(
            must_ok(state_hash.to_u64(), "u64"),
            sync_hash_probe(&mut host)
        );
    }
    host.session_mut().pending_event = Value::Null;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.6);
    }
    host.session_mut().season_time_used = 0.6;
    assert_err_code(
        &send_cmd(&mut host, custom_forge_cmd(1, &["i20", "i21"])),
        "season_spent",
        "post-one-shot refusal",
    );

    // 5. Arm one-shot then post persistent flag=false -> clears one-shot too.
    assert!(matches!(
        world_misc_rollover(&mut host, Some("once"), Some(true)),
        Reply::ActionAck { .. }
    ));
    assert!(matches!(
        world_misc_rollover(&mut host, None, Some(false)),
        Reply::ActionAck { .. }
    ));
    assert_err_code(
        &send_cmd(&mut host, custom_forge_cmd(1, &["i20", "i21"])),
        "season_spent",
        "persistent false must clear one-shot too",
    );
}

#[test]
fn t050_rollover_supports_all_1season_refining_ops_and_alchemy_craft() {
    let gd = load_gd();
    let recipe_id = "tu_khi_dan";
    let setup_rich = |seed: u64, spent: f64, cap10: bool| -> (SimHost, PersonId) {
        let (mut h, pid) = make_host(Arc::clone(&gd), seed, 0, 100_000.0, false, spent, |p| {
            p.skills
                .get_or_insert_with(OrdMap::new)
                .insert("dan_dao".to_owned(), SkillEntryRecord { level: 5, xp: 0.0 });
            if cap10 {
                p.capabilities = Some(json!([10]));
            }
            p.equipped = Some(json!(["i30"]));
            p.sealing_job = Some(json!({
                "kind": "seal_phu_bao",
                "template_id": "hoa_cau",
                "sealed_art_id": "spark",
                "sealed_element": "hoa",
                "tier": 0,
                "step": 0,
                "max_steps": 2,
                "paused": false,
                "reserved_ink": 10,
                "source_item_id": "i30",
                "target_item_id": "i30",
                "reserved_items": []
            }));
        });
        add_artifact(
            &mut h,
            30,
            0,
            1,
            Some(json!([{"id": "atk_flat", "key": "atk", "op": "add", "value": 4.0}])),
            None,
        );
        add_artifact(&mut h, 31, 0, 3, None, Some(json!(["blade-flash"])));
        let mat_i22 = must_some(ItemId::from_raw(22), "i22");
        h.db_mut().upsert_item(
            mat_i22,
            ItemRecord {
                id: mat_i22.to_string(),
                template_id: Some("tu_kim_sa".to_owned()),
                name: Some("tu_kim_sa".to_owned()),
                kind: Some("material".to_owned()),
                owner_id: Some("p1".to_owned()),
                rarity: Some(4),
                value: Some(500.0),
                qty: Some(4.0),
                ..ItemRecord::default()
            },
        );
        let bag_i29 = must_some(ItemId::from_raw(29), "i29");
        h.db_mut().upsert_item(
            bag_i29,
            ItemRecord {
                id: bag_i29.to_string(),
                template_id: Some("tru_vat_dai".to_owned()),
                name: Some("Storage Pouch".to_owned()),
                kind: Some("storage".to_owned()),
                owner_id: Some("p1".to_owned()),
                rarity: Some(1),
                capacity: Some(json!(150)),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
        let h_i40 = must_some(ItemId::from_raw(40), "i40");
        h.db_mut().upsert_item(
            h_i40,
            ItemRecord {
                id: h_i40.to_string(),
                template_id: Some("ngung_khi_thao".to_owned()),
                name: Some("ngung_khi_thao".to_owned()),
                kind: Some("herb".to_owned()),
                owner_id: Some("p1".to_owned()),
                age: Some(20.0),
                qty: Some(4.0),
                value: Some(10.0),
                ..ItemRecord::default()
            },
        );
        (h, pid)
    };

    let ref_cmd = |op: &str, item: Option<&str>, mats: &[&str]| Command::RefiningOp {
        op: op.to_owned(),
        item_id: item.map(str::to_owned),
        recipe_id: None,
        tier: Some(1),
        material_ids: mats.iter().map(|s| (*s).to_owned()).collect(),
        extra_key: None,
        variant_elem: None,
        bound: None,
    };

    let cases: Vec<(Command, &str)> = vec![
        (
            ref_cmd("tier_raise", Some("i30"), &["i20", "i21", "i22"]),
            "tier_raise",
        ),
        (
            ref_cmd("temper_affixes", Some("i30"), &["i20", "i21"]),
            "temper_affixes",
        ),
        (
            ref_cmd("elevate_grade", Some("i30"), &["i20", "i21"]),
            "elevate_grade",
        ),
        (
            ref_cmd("reattune_masterwork_art", Some("i31"), &["i20", "i21"]),
            "reattune_masterwork_art",
        ),
        (ref_cmd("attune_natal", Some("i30"), &[]), "attune_natal"),
        (ref_cmd("multi_step", None, &[]), "multi_step"),
        (
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: recipe_id.to_owned(),
                qty: 1,
                target_item_id: None,
                herb_picks: None,
            },
            "craft_alchemy",
        ),
        (
            Command::CraftAction {
                action: "tier_raise".to_owned(),
                recipe_id: String::new(),
                qty: 1,
                target_item_id: Some("i30".to_owned()),
                herb_picks: None,
            },
            "craft_tier_raise",
        ),
    ];

    for (cmd, label) in cases {
        let (mut ha, _) = setup_rich(700, 0.6, false);
        assert!(matches!(
            send_cmd(
                &mut ha,
                Command::PassSeason {
                    observer_only: false
                }
            ),
            Reply::SeasonReport { .. }
        ));
        let ra = send_cmd(&mut ha, cmd.clone());
        let (mut hb, pid_b) = setup_rich(700, 0.6, false);
        assert!(matches!(
            world_misc_rollover(&mut hb, Some("once"), Some(true)),
            Reply::ActionAck { .. }
        ));
        let rb = send_cmd(&mut hb, cmd);
        match (&ra, &rb) {
            (Reply::ActionAck { .. }, Reply::ActionAck { .. }) => {
                assert_eq!(hb.session().season, 1, "{label} must roll into season 1");
                assert_eq!(
                    hb.session().season,
                    ha.session().season,
                    "{label} season mismatch"
                );
                assert_eq!(hb.state_hash(), ha.state_hash(), "{label} hash mismatch");
                assert!(hb.db().ledger_gap().abs() < 1e-6, "{label} ledger gap");
                assert!(
                    hb.db()
                        .people
                        .get(pid_b)
                        .is_some_and(|p| !p.extras.contains_key(FOCUS_ROLLOVER_ONCE_KEY)),
                    "{label} one-shot flag must be consumed"
                );
            }
            _ => panic!("{label} outcome mismatch: manual={ra:?} rollover={rb:?}"),
        }
    }

    // Invalid inputs on extended ops fail preflight with 0 season advance.
    let (mut h_bad, _) = setup_rich(701, 0.6, false);
    assert!(matches!(
        world_misc_rollover(&mut h_bad, None, Some(true)),
        Reply::ActionAck { .. }
    ));
    if let Some(p) = h_bad
        .db_mut()
        .people
        .get_mut(must_some(PersonId::from_raw(1), "p1"))
    {
        p.equipped = Some(json!([]));
        p.sealing_job = Some(json!({"kind": "seal_phu_bao", "paused": true}));
    }
    let _ = h_bad
        .db_mut()
        .remove_item(must_some(ItemId::from_raw(40), "i40"));
    let hb0 = sync_hash_probe(&mut h_bad);
    assert_err_code(
        &send_cmd(&mut h_bad, ref_cmd("attune_natal", Some("i30"), &[])),
        "not_equipped",
        "unequipped natal",
    );
    assert_err_code(
        &send_cmd(&mut h_bad, ref_cmd("multi_step", None, &[])),
        "job_paused",
        "paused multi_step",
    );
    assert_err_code(
        &send_cmd(
            &mut h_bad,
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: "__missing_recipe".to_owned(),
                qty: 1,
                target_item_id: None,
                herb_picks: None,
            },
        ),
        "unknown_recipe",
        "bad alchemy recipe",
    );
    assert_err_code(
        &send_cmd(
            &mut h_bad,
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: "tu_khi_dan".to_owned(),
                qty: 1,
                target_item_id: None,
                herb_picks: None,
            },
        ),
        "missing_ingredients",
        "missing herb on valid alchemy recipe",
    );
    assert_err_code(
        &send_cmd(
            &mut h_bad,
            ref_cmd("tier_raise", Some("i30"), &["i20", "i21"]),
        ),
        "missing_element_catalyst",
        "tier_raise missing kim catalyst",
    );
    assert_eq!(h_bad.session().season, 0);
    assert_eq!(h_bad.state_hash(), hb0);

    // Cap #10 Alchemy: spent=0.5 qty=1 fits without rolling; spent=0.5 qty=2 rolls!
    let (mut hc1, _) = setup_rich(702, 0.5, true);
    assert!(matches!(
        world_misc_rollover(&mut hc1, None, Some(true)),
        Reply::ActionAck { .. }
    ));
    let rc1 = send_cmd(
        &mut hc1,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: recipe_id.to_owned(),
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    );
    assert!(
        matches!(rc1, Reply::ActionAck { .. }),
        "Cap #10 0.5+0.5 must succeed: {rc1:?}"
    );
    assert_eq!(
        hc1.session().season,
        0,
        "Cap #10 0.5+0.5 must fit without rolling"
    );

    let (mut hc2, _) = setup_rich(703, 0.5, true);
    assert!(matches!(
        world_misc_rollover(&mut hc2, None, Some(true)),
        Reply::ActionAck { .. }
    ));
    let rc2 = send_cmd(
        &mut hc2,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: recipe_id.to_owned(),
            qty: 2,
            target_item_id: None,
            herb_picks: None,
        },
    );
    assert!(
        matches!(
            rc2,
            Reply::ActionAck { .. }
                | Reply::SeasonReport {
                    blocker: Some(_),
                    ..
                }
        ),
        "Cap #10 0.5+1.0 must roll into next season: {rc2:?}"
    );
    assert_eq!(
        hc2.session().season,
        1,
        "Cap #10 0.5+1.0 must roll into next season"
    );

    // Non-focus ops bypass rollover and remain usable during pending_event.
    let (mut h_ev, _) = setup_rich(704, 0.6, false);
    assert!(matches!(
        world_misc_rollover(&mut h_ev, None, Some(true)),
        Reply::ActionAck { .. }
    ));
    h_ev.session_mut().pending_event = json!({"id": "ev_open", "choices": []});
    let r_plant = send_cmd(
        &mut h_ev,
        Command::CraftAction {
            action: "plant".to_owned(),
            recipe_id: "linh_chi".to_owned(),
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    );
    assert!(
        !matches!(&r_plant, Reply::Error { error } if error.code == "event_waiting"),
        "plant must remain allowed during pending_event: {r_plant:?}"
    );
    assert_eq!(h_ev.session().season, 0, "plant must never roll season");
}
