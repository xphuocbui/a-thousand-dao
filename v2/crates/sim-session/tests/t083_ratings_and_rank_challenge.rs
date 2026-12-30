//! Wave 5A `T-083` integration & R8 regression suite (`REG-W5AR8-01..10`):
//! 1. Priority live ratings batch rotation (sandbox-gated watched/god tiers, pre-`S8b_ties` dirty
//!    capture, `"provisional"` priority, fresh-panel cooldown, wave-budget-proportional sizing).
//! 2. Mortal 'Challenge for Rank' loop (Formulas D Elo update, canonical `"rated"` state & `id`,
//!    live `tie.soft` enmity + float attitude, `guards.rs` SSOT parity, FoW gate, `alloc_id`).

use std::collections::BTreeSet;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{Command, RankingRowDto, RankingsView, Reply, ViewReq, WireRequest};
use sim_combat::ranking::{PanelJobIn, PanelKnobs};
use sim_combat::types::Profile;
use sim_core::{IdKey, OrdMap, PersonId, PlaceId, TieId};
use sim_data::records_world::RatingSeedsRecord;
use sim_data::{
    DataVal, FsAssetSource, GameData, PersonRecord, PlaceRecord, RatingRecord, TieRecord,
};
use sim_session::SimHost;
use sim_session::ticker::{
    build_static_ratings_ladder, select_live_ratings_batch_ids,
    select_live_ratings_batch_ids_with_dirty,
};
use sim_session::views::world::{RankingsQuery, build_rankings_query};
use sim_session::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};
use sim_state::{SessionState, WorldDb};
use sim_world::rating_bg_compile::{
    RatingBudgetConfig, SeasonBatchInput, run_season_batch_with_meta,
};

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

fn pid(n: u32) -> PersonId {
    PersonId::from_u32(n).unwrap_or_else(|| PersonId::from_u32(1).unwrap_or_else(|| loop {}))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::from_u32(n).unwrap_or_else(|| PlaceId::from_u32(1).unwrap_or_else(|| loop {}))
}

fn make_person(n: u32, name: &str, realm: i64, age: f64) -> (PersonId, PersonRecord) {
    let id = pid(n);
    (
        id,
        PersonRecord {
            id: id.to_string(),
            name: name.to_owned(),
            alive: true,
            realm_index: realm,
            stage: 1,
            level: realm * 10 + 5,
            age,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    )
}

fn insert_rating(db: &mut WorldDb, id: PersonId, base: f64, realm: i64, state: &str, n: i64) {
    let key = id.to_string();
    db.ratings.insert(
        key.clone(),
        RatingRecord {
            id: key,
            base: Some(base),
            offset: Some(0.0),
            prev: Some(base),
            prev_realm: Some(realm),
            n: Some(n),
            realm: Some(realm),
            state: Some(state.to_owned()),
            ..RatingRecord::default()
        },
    );
}

fn insert_rated_fresh(db: &mut WorldDb, id: PersonId, base: f64, realm: i64, season: i64) {
    insert_rating(db, id, base, realm, "rated", 10);
    if let Some(rec) = db.ratings.get_mut(&id.to_string()) {
        rec.seeds = Some(RatingSeedsRecord {
            season,
            counts: OrdMap::new(),
        });
    }
}

fn set_sandbox_latched(db: &mut WorldDb, latched: bool) {
    let obs = db.world.w_observer_state.get_or_insert_with(OrdMap::new);
    obs.insert("id".to_owned(), json!("w_observer_state"));
    obs.insert("sandbox_latched".to_owned(), json!(latched));
}

fn add_visible_place(db: &mut WorldDb, n: u32, name: &str, hidden: bool) {
    db.places.insert(
        lid(n),
        PlaceRecord {
            id: format!("l{n}"),
            name: name.to_owned(),
            kind: Some(if hidden { "secret" } else { "town" }.to_owned()),
            hidden: hidden.then_some(true),
            ..PlaceRecord::default()
        },
    );
}

fn build_rank_challenge_host() -> TestRes<SimHost> {
    let mut host = SimHost::new(8301);
    let mut db = WorldDb::new();
    add_visible_place(&mut db, 1, "Azure Market", false);

    // Seed 30 realm-1 cultivators ranked #1..#30 at visible `l1` (known to player p25).
    for n in 1..=30_u32 {
        let (id, mut rec) = make_person(n, &format!("Disciple_{n:02}"), 1, 30.0 + f64::from(n));
        if n == 25 {
            rec.is_player = true;
            rec.power = Some(500.0);
        } else {
            rec.power = Some(100.0);
        }
        if n == 22 {
            rec.attitude = Some(json!(-45));
        }
        db.upsert_person(id, rec);
        insert_rating(&mut db, id, 10_000.0 - f64::from(n) * 10.0, 1, "rated", 10);
    }
    let (p99, r99) = make_person(99, "Elder Other Realm", 2, 200.0);
    db.upsert_person(p99, r99);
    insert_rating(&mut db, p99, 25_000.0, 2, "rated", 12);

    let tid = TieId::from_u32(1).ok_or("tid")?;
    db.upsert_tie(
        tid,
        TieRecord {
            id: "t1".to_owned(),
            a: "p25".to_owned(),
            b: "p23".to_owned(),
            feud: Some(json!({ "intensity": 60 })),
            ..TieRecord::default()
        },
    );

    let mut sess = SessionState {
        player_id: "p25".to_owned(),
        year: 1200,
        season: 0,
        season_time_used: 0.0,
        ..SessionState::default()
    };
    sess.knowledge.insert("places".to_owned(), json!(["l1"]));
    host.install_world_state(1200, 0, 8301, 8301, db, false);
    *host.session_mut() = sess;
    Ok(host)
}

fn post_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let raw = serde_json::to_string(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    let bytes = host.post(raw.as_bytes());
    Ok(serde_json::from_slice(&bytes)?)
}

fn post_view(host: &mut SimHost, view: ViewReq) -> TestRes<Reply> {
    let raw = serde_json::to_string(&WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    })?;
    let bytes = host.post(raw.as_bytes());
    Ok(serde_json::from_slice(&bytes)?)
}

fn query_rankings(host: &mut SimHost) -> TestRes<RankingsView> {
    let Reply::Rankings(view) = post_view(
        host,
        ViewReq::Rankings {
            realm_filter: None,
            offset: 0,
            limit: 100,
            query: None,
            sort_by: None,
            sort_dir: None,
            known_only: None,
            location_filter: None,
            subject_id: None,
        },
    )?
    else {
        return Err("expected Rankings reply".into());
    };
    Ok(view)
}

#[test]
fn t083_ratings_batch_priority_order_and_determinism() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::new();
    let mut panel = Vec::new();
    for n in 1..=120_u32 {
        let (id, mut rec) = make_person(n, &format!("Cult_{n:03}"), 2, 40.0 + f64::from(n));
        match n {
            1 => rec.is_player = true,
            2 => rec.observer_watched = Some(true),
            4 => {
                rec.extras.insert("divine_touched".to_owned(), json!(true));
            }
            5 => {
                rec.cast_key = Some("cast_hero".to_owned());
            }
            _ => {}
        }
        db.upsert_person(id, rec);
        panel.push(id);
        match n {
            8 => {}
            5 => insert_rating(&mut db, id, 100.0, 1, "rated", 10),
            7 => insert_rating(&mut db, id, 100.0, 2, "stale", 10),
            _ => insert_rating(&mut db, id, 20_000.0 - f64::from(n) * 100.0, 2, "rated", 10),
        }
    }
    db.mark_hook_dirty(pid(6));
    let mut obs = OrdMap::new();
    obs.insert("id".to_owned(), json!("w_observer_state"));
    obs.insert("sandbox_latched".to_owned(), json!(true));
    obs.insert("watchlist_npcs".to_owned(), json!(["p2", "p3"]));
    obs.insert("watchlist_stars".to_owned(), json!({"p2": 2, "p3": 1}));
    db.world.w_observer_state = Some(obs);

    let batch_a = select_live_ratings_batch_ids(&db, &gd, &panel, 4800, 4, true);
    let batch_b = select_live_ratings_batch_ids(&db, &gd, &panel, 4800, 4, true);
    assert_eq!(batch_a, batch_b, "selection must be 100% deterministic");
    let pos = |n: u32| -> Result<usize, String> {
        batch_a
            .iter()
            .position(|&x| x == pid(n))
            .ok_or_else(|| format!("missing p{n} in batch {batch_a:?}"))
    };
    assert_eq!(pos(1)?, 0);
    assert_eq!(pos(2)?, 1);
    assert_eq!(pos(3)?, 2);
    assert_eq!(pos(4)?, 3);
    assert_eq!(pos(5)?, 4);
    assert!(pos(6)? < pos(8)?);
    assert!(pos(7)? < pos(8)?);
    let unique: BTreeSet<_> = batch_a.iter().map(|p| p.get()).collect();
    assert_eq!(unique.len(), batch_a.len());
    let batch_next = select_live_ratings_batch_ids(&db, &gd, &panel, 4804, 4, true);
    assert_eq!(batch_next[0], pid(1));
    assert_eq!(batch_next[1], pid(2));
    assert_ne!(batch_a, batch_next);
    Ok(())
}

#[test]
fn t083_observer_budget_scaling_expands_batch_and_includes_realm_top50() -> TestRes {
    let base_gd = shared_gd()?;
    let mut big_gd = (*base_gd).clone();
    big_gd.observer_mode.ratings.insert(
        "observer_season_fight_budget".to_owned(),
        DataVal::Int(20_000),
    );
    let mut db = WorldDb::new();
    let mut panel = Vec::new();
    for n in 1..=200_u32 {
        let realm = ((n - 1) % 5) as i64;
        let (id, mut rec) = make_person(n, &format!("Npc_{n:03}"), realm, 50.0 + f64::from(n));
        if n == 1 {
            rec.is_player = true;
        }
        db.upsert_person(id, rec);
        panel.push(id);
        insert_rating(
            &mut db,
            id,
            50_000.0 - f64::from(n) * 100.0,
            realm,
            "rated",
            10,
        );
    }
    let small_batch = select_live_ratings_batch_ids(&db, &base_gd, &panel, 0, 4, true);
    let large_batch = select_live_ratings_batch_ids(&db, &big_gd, &panel, 0, 4, true);
    assert!(large_batch.len() > small_batch.len());
    for leader in 1..=5_u32 {
        assert!(
            small_batch.contains(&pid(leader)),
            "missing leader p{leader}"
        );
    }
    let next_small_batch = select_live_ratings_batch_ids(&db, &base_gd, &panel, 4, 4, true);
    assert_ne!(small_batch, next_small_batch);
    Ok(())
}

#[test]
fn t083_rankings_eligibility_and_challenge_for_rank_loop() -> TestRes {
    let mut host = build_rank_challenge_host()?;
    let obs_view = build_rankings_query(
        &RankingsQuery {
            limit: 50,
            ..RankingsQuery::default()
        },
        Some(host.session()),
        true,
        host.db(),
        None,
    );
    assert!(
        obs_view
            .rows
            .iter()
            .all(|r| r.can_challenge_for_rank.is_none())
    );
    assert!(obs_view.rows.iter().all(|r| r.challenge_reason.is_none()));

    let view = query_rankings(&mut host)?;
    let row = |id: &str| -> Result<&RankingRowDto, String> {
        view.rows
            .iter()
            .find(|r| r.person_id == id)
            .ok_or_else(|| format!("missing row {id}"))
    };
    assert_eq!(row("p25")?.challenge_reason.as_deref(), Some("self"));
    assert_eq!(
        row("p99")?.challenge_reason.as_deref(),
        Some("different_realm")
    );
    assert_eq!(
        row("p4")?.challenge_reason.as_deref(),
        Some("out_of_rank_band")
    );
    assert_eq!(
        row("p23")?.challenge_reason.as_deref(),
        Some("hostile_opponent")
    );
    assert_eq!(
        row("p22")?.challenge_reason.as_deref(),
        Some("hostile_opponent")
    );
    assert_eq!(row("p5")?.can_challenge_for_rank, Some(true));
    assert_eq!(row("p24")?.can_challenge_for_rank, Some(true));

    for (target, expected_code) in [
        ("p25", "self"),
        ("p99", "different_realm"),
        ("p4", "out_of_rank_band"),
        ("p23", "hostile_opponent"),
    ] {
        let rep = post_cmd(
            &mut host,
            Command::ChallengeForRank {
                target_id: target.to_owned(),
            },
        )?;
        match rep {
            Reply::Error { error } => assert_eq!(error.code, expected_code),
            other => return Err(format!("expected Error({expected_code}), got {other:?}").into()),
        }
    }

    let win_rep = post_cmd(
        &mut host,
        Command::ChallengeForRank {
            target_id: "p26".to_owned(),
        },
    )?;
    assert!(
        matches!(win_rep, Reply::ActionAck { ref action, .. } if action == "challenge_for_rank")
    );
    assert!((host.session().season_time_used - 0.25).abs() < 1e-9);
    let dirty = host.db().hook_dirty_snapshot();
    assert!(dirty.contains(&pid(25)));
    assert!(dirty.contains(&pid(26)));

    let cd_rep = post_cmd(
        &mut host,
        Command::ChallengeForRank {
            target_id: "p24".to_owned(),
        },
    )?;
    assert!(matches!(cd_rep, Reply::Error { ref error } if error.code == "challenge_cooldown"));

    if let Some(p) = host.db_mut().people.get_mut(pid(25)) {
        p.extras
            .insert("last_rank_challenge_season".to_owned(), json!(4798));
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let opp_cd = post_cmd(
        &mut host,
        Command::ChallengeForRank {
            target_id: "p26".to_owned(),
        },
    )?;
    assert!(matches!(opp_cd, Reply::Error { ref error } if error.code == "opponent_cooldown"));

    host.session_mut().season_time_used = 0.90;
    if let Some(p) = host.db_mut().people.get_mut(pid(25)) {
        p.season_time_used = Some(0.90);
    }
    let ap_rep = post_cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "challenge_for_rank".to_owned(),
            target_id: Some("p24".to_owned()),
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
        },
    )?;
    assert!(matches!(ap_rep, Reply::Error { ref error } if error.code == "season_spent"));
    Ok(())
}

#[test]
fn t083_wire_backward_compatibility() -> TestRes {
    let legacy: RankingsView = serde_json::from_value(json!({
        "ratings_season": 4800,
        "realm_filter": null,
        "offset": 0,
        "limit": 50,
        "total": 1,
        "rows": [{
            "rank": 1,
            "person_id": "p1",
            "name": "Legacy Hero",
            "sect_id": null,
            "sect_name": null,
            "realm_index": 2,
            "level": 25,
            "rating": 2000.0,
            "prev_rating": 1990.0,
            "matches": 10
        }]
    }))?;
    assert_eq!(legacy.rows[0].can_challenge_for_rank, None);
    assert_eq!(legacy.rows[0].challenge_reason, None);
    let cmd = Command::ChallengeForRank {
        target_id: "p24".to_owned(),
    };
    let wire = serde_json::to_value(&cmd)?;
    assert_eq!(wire["kind"], "challenge_for_rank");
    assert_eq!(serde_json::from_value::<Command>(wire)?, cmd);
    Ok(())
}

/// `REG-W5AR8-01` (`R8-P0-01`): negative Elo stays negative (NO `.max(0.0)` inversion) and offsets
/// remain strictly bounded within `[-offset_cap, +offset_cap]` (`±200.0`).
#[test]
fn reg_w5ar8_01_negative_elo_and_offset_cap() -> TestRes {
    // Loss path: p25 (-8000) loses to p24 (-7500).
    let mut host = build_rank_challenge_host()?;
    for (id, base) in [(pid(25), -8_000.0), (pid(24), -7_500.0)] {
        if let Some(p) = host.db_mut().people.get_mut(id) {
            p.realm_index = 0;
        }
        insert_rating(host.db_mut(), id, base, 0, "rated", 10);
    }
    let rep_loss = post_cmd(
        &mut host,
        Command::ChallengeForRank {
            target_id: "p24".to_owned(),
        },
    )?;
    assert!(
        matches!(rep_loss, Reply::ActionAck { .. }),
        "expected ActionAck on loss path, got {rep_loss:?}"
    );
    let r25 = host.db().ratings.get("p25").ok_or("missing p25")?;
    let r24 = host.db().ratings.get("p24").ok_or("missing p24")?;
    let p25_after = r25.base.unwrap_or(0.0) + r25.offset.unwrap_or(0.0);
    let p24_after = r24.base.unwrap_or(0.0) + r24.offset.unwrap_or(0.0);
    assert!(
        p25_after < -8_000.0 && p25_after.is_finite(),
        "p25_after={p25_after}"
    );
    assert!(
        p24_after > -7_500.0 && p24_after.is_finite(),
        "p24_after={p24_after}"
    );
    assert!(r25.offset.unwrap_or(0.0).abs() <= 200.0);
    assert!(r24.offset.unwrap_or(0.0).abs() <= 200.0);

    // Win path + offset_cap clamp: equal total ratings (-7805.0) near ±195 give ea = 0.5, k = 24,
    // unclamped ±207.0 -> must clamp strictly to ±200.0.
    let mut win_host = build_rank_challenge_host()?;
    for (id, base, off) in [(pid(25), -8_000.0, 195.0), (pid(26), -7_610.0, -195.0)] {
        if let Some(p) = win_host.db_mut().people.get_mut(id) {
            p.realm_index = 0;
        }
        insert_rating(win_host.db_mut(), id, base, 0, "rated", 10);
        if let Some(rec) = win_host.db_mut().ratings.get_mut(&id.to_string()) {
            rec.offset = Some(off);
        }
    }
    let rep_win = post_cmd(
        &mut win_host,
        Command::ChallengeForRank {
            target_id: "p26".to_owned(),
        },
    )?;
    assert!(
        matches!(rep_win, Reply::ActionAck { .. }),
        "expected ActionAck on win path, got {rep_win:?}"
    );
    let w25 = win_host.db().ratings.get("p25").ok_or("missing w25")?;
    let w26 = win_host.db().ratings.get("p26").ok_or("missing w26")?;
    let w25_after = w25.base.unwrap_or(0.0) + w25.offset.unwrap_or(0.0);
    let w26_after = w26.base.unwrap_or(0.0) + w26.offset.unwrap_or(0.0);
    assert_eq!(w25.offset, Some(200.0), "winner offset must clamp at +200");
    assert_eq!(w26.offset, Some(-200.0), "loser offset must clamp at -200");
    assert!(w26_after < -7_805.0 && w25_after > -7_805.0);
    Ok(())
}

/// `REG-W5AR8-02` (`R8-P0-02`): non-sandbox worlds ignore ALL watchlist fields (`ADR-0017` / `m19`),
/// while `sandbox_latched == true` promotes watched NPCs into Tier 2.
#[test]
fn reg_w5ar8_02_sandbox_gate_for_watchlist_priority() -> TestRes {
    let gd = shared_gd()?;
    let mut db_plain = WorldDb::new();
    let mut panel = Vec::new();
    for n in 1..=80_u32 {
        let (id, rec) = make_person(n, &format!("Npc_{n:03}"), 2, 40.0 + f64::from(n));
        db_plain.upsert_person(id, rec);
        panel.push(id);
        insert_rated_fresh(&mut db_plain, id, 10_000.0 - f64::from(n) * 50.0, 2, 4800);
    }
    let mut db_watched = db_plain.clone();
    for n in 40..=71_u32 {
        if let Some(p) = db_watched.people.get_mut(pid(n)) {
            p.observer_watched = Some(true);
        }
    }
    let mut obs = OrdMap::new();
    obs.insert("id".to_owned(), json!("w_observer_state"));
    obs.insert(
        "watchlist_npcs".to_owned(),
        json!((40..=71).map(|n| format!("p{n}")).collect::<Vec<_>>()),
    );
    obs.insert(
        "watchlist_stars".to_owned(),
        serde_json::Value::Object((40..=71).map(|n| (format!("p{n}"), json!(2))).collect()),
    );
    db_watched.world.w_observer_state = Some(obs);

    let plain_batch = select_live_ratings_batch_ids(&db_plain, &gd, &panel, 4801, 4, true);
    let watched_ro = select_live_ratings_batch_ids(&db_watched, &gd, &panel, 4801, 4, true);
    assert_eq!(
        plain_batch, watched_ro,
        "read-only observer must ignore watchlists"
    );

    set_sandbox_latched(&mut db_watched, true);
    let watched_sb = select_live_ratings_batch_ids(&db_watched, &gd, &panel, 4801, 4, true);
    assert_ne!(
        plain_batch, watched_sb,
        "sandbox must prioritize watched NPCs"
    );
    assert!(watched_sb.iter().any(|p| (40..=71).contains(&p.get())));
    Ok(())
}

/// `REG-W5AR8-03` (`R8-P0-03`): Challenge for Rank preserves canonical `state = "rated"`, stamps
/// `rec.id = key`, passes `verify_non_table_map_ids`, and records chronicle via `alloc_id("events")`.
#[test]
fn reg_w5ar8_03_rated_state_rec_id_and_event_alloc_id() -> TestRes {
    let mut host = build_rank_challenge_host()?;
    for id in [pid(25), pid(24)] {
        if let Some(p) = host.db_mut().people.get_mut(id) {
            p.realm_index = 4;
        }
        insert_rating(host.db_mut(), id, 85_000.0, 4, "rated", 10);
        if id == pid(25)
            && let Some(rec) = host.db_mut().ratings.get_mut("p25")
        {
            rec.id.clear();
        }
    }
    let next_ev_before = host.db().next_ids.get("events").copied().unwrap_or(1);
    let _ = post_cmd(
        &mut host,
        Command::ChallengeForRank {
            target_id: "p24".to_owned(),
        },
    )?;
    for key in ["p25", "p24"] {
        let rec = host.db().ratings.get(key).ok_or("missing rating")?;
        assert_eq!(rec.id, key);
        assert_eq!(rec.state.as_deref(), Some("rated"));
    }
    assert!(host.db().verify_non_table_map_ids().is_ok());
    let next_ev_after = host.db().next_ids.get("events").copied().unwrap_or(1);
    assert!(
        next_ev_after > next_ev_before,
        "event must allocate via db.alloc_id"
    );
    Ok(())
}

/// `REG-W5AR8-04` (`R8-P0-04` + `NIT-04`): live `tie.soft` enmity schema + decay + rival + float attitude.
#[test]
fn reg_w5ar8_04_live_enmity_schema_decay_rival_and_float_attitude() -> TestRes {
    let mut host = build_rank_challenge_host()?;
    // p21: active live enmity soft tie -> hostile_opponent
    host.db_mut().upsert_tie(
        TieId::from_u32(2).ok_or("t2")?,
        TieRecord {
            id: "t2".to_owned(),
            a: "p25".to_owned(),
            b: "p21".to_owned(),
            soft: Some(json!({"kind": "enmity", "dir": {"p25": {"s": 5000, "set": 4800}}})),
            ..TieRecord::default()
        },
    );
    // p20: decayed enmity -> eligible
    host.db_mut().upsert_tie(
        TieId::from_u32(3).ok_or("t3")?,
        TieRecord {
            id: "t3".to_owned(),
            a: "p25".to_owned(),
            b: "p20".to_owned(),
            soft: Some(json!({"kind": "enmity", "dir": {"p25": {"s": 100, "set": 100}}})),
            ..TieRecord::default()
        },
    );
    // p19: rival soft tie -> eligible
    host.db_mut().upsert_tie(
        TieId::from_u32(4).ok_or("t4")?,
        TieRecord {
            id: "t4".to_owned(),
            a: "p25".to_owned(),
            b: "p19".to_owned(),
            soft: Some(json!({"kind": "rival", "s": 5000, "set": 4800})),
            ..TieRecord::default()
        },
    );
    // p18: float attitude -45.0 -> hostile_opponent
    if let Some(p) = host.db_mut().people.get_mut(pid(18)) {
        p.attitude = Some(json!(-45.0));
    }

    let view = query_rankings(&mut host)?;
    let row = |id: &str| view.rows.iter().find(|r| r.person_id == id);
    assert_eq!(
        row("p21").and_then(|r| r.challenge_reason.as_deref()),
        Some("hostile_opponent")
    );
    assert_eq!(
        row("p18").and_then(|r| r.challenge_reason.as_deref()),
        Some("hostile_opponent")
    );
    assert_eq!(
        row("p20").and_then(|r| r.can_challenge_for_rank),
        Some(true)
    );
    assert_eq!(
        row("p19").and_then(|r| r.can_challenge_for_rank),
        Some(true)
    );
    for target in ["p21", "p18"] {
        let rep = post_cmd(
            &mut host,
            Command::ChallengeForRank {
                target_id: target.to_owned(),
            },
        )?;
        assert!(matches!(rep, Reply::Error { ref error } if error.code == "hostile_opponent"));
    }
    Ok(())
}

/// `REG-W5AR8-05` (`R8-NEW-01`): freshly rated NPCs (`seeds.season == 4800`) are skipped by Tier 5/6
/// at `abs_s = 4801, period = 1` in favor of unrated NPCs.
#[test]
fn reg_w5ar8_05_fresh_rated_cooldown_skips_in_tier5_and_tier6() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::new();
    let mut panel = Vec::new();
    for n in 1..=120_u32 {
        let (id, rec) = make_person(n, &format!("Npc_{n:03}"), 1, 30.0 + f64::from(n));
        db.upsert_person(id, rec);
        panel.push(id);
        if n <= 80 {
            insert_rated_fresh(&mut db, id, 10_000.0 - f64::from(n) * 10.0, 1, 4800);
        }
    }
    let batch = select_live_ratings_batch_ids(&db, &gd, &panel, 4801, 1, false);
    assert!(!batch.is_empty());
    assert!(
        batch.iter().all(|p| p.get() > 80),
        "freshly rated p1..=p80 must not be re-paneled 1 season later; got {batch:?}"
    );
    Ok(())
}

/// `REG-W5AR8-06` (`R8-P1-01`): exact 1:1 `RankingRowDto.challenge_reason == Command error.code`
/// parity across `event_waiting`, `perk_waiting`, `life_over`, and `no_player`.
#[test]
fn reg_w5ar8_06_view_command_guards_ssot_parity() -> TestRes {
    // (a) event_waiting
    let mut h = build_rank_challenge_host()?;
    h.session_mut().pending_event = json!({"id": "ev1", "choices": [{"id": "c1"}]});
    let r = query_rankings(&mut h)?;
    let cmd = post_cmd(
        &mut h,
        Command::ChallengeForRank {
            target_id: "p24".to_owned(),
        },
    )?;
    let vr = r
        .rows
        .iter()
        .find(|x| x.person_id == "p24")
        .and_then(|x| x.challenge_reason.as_deref());
    assert_eq!(vr, Some("event_waiting"));
    assert!(matches!(cmd, Reply::Error { ref error } if error.code == "event_waiting"));

    // (b) perk_waiting
    let mut h = build_rank_challenge_host()?;
    h.session_mut().pending_perk_offer = vec![json!({"id": "pk1"})];
    let r = query_rankings(&mut h)?;
    let cmd = post_cmd(
        &mut h,
        Command::ChallengeForRank {
            target_id: "p24".to_owned(),
        },
    )?;
    let vr = r
        .rows
        .iter()
        .find(|x| x.person_id == "p24")
        .and_then(|x| x.challenge_reason.as_deref());
    assert_eq!(vr, Some("perk_waiting"));
    assert!(matches!(cmd, Reply::Error { ref error } if error.code == "perk_waiting"));

    // (c) life_over
    let mut h = build_rank_challenge_host()?;
    if let Some(p) = h.db_mut().people.get_mut(pid(25)) {
        p.alive = false;
    }
    h.session_mut().life_over = true;
    let r = query_rankings(&mut h)?;
    let cmd = post_cmd(
        &mut h,
        Command::ChallengeForRank {
            target_id: "p24".to_owned(),
        },
    )?;
    let vr = r
        .rows
        .iter()
        .find(|x| x.person_id == "p24")
        .and_then(|x| x.challenge_reason.as_deref());
    assert_eq!(vr, Some("life_over"));
    assert!(matches!(cmd, Reply::Error { ref error } if error.code == "life_over"));

    // (d) non-player ID -> no_player
    let mut h = build_rank_challenge_host()?;
    h.session_mut().player_id = "p26".to_owned();
    let r = query_rankings(&mut h)?;
    let cmd = post_cmd(
        &mut h,
        Command::ChallengeForRank {
            target_id: "p24".to_owned(),
        },
    )?;
    let vr = r
        .rows
        .iter()
        .find(|x| x.person_id == "p24")
        .and_then(|x| x.challenge_reason.as_deref());
    assert_eq!(vr, Some("no_player"));
    assert!(matches!(cmd, Reply::Error { ref error } if error.code == "no_player"));
    Ok(())
}

/// `REG-W5AR8-07` (`R8-P1-02`): Mortal FoW gate runs strictly BEFORE hostility (zero attitude leak,
/// zero hidden-place bypass even for previously met NPCs).
#[test]
fn reg_w5ar8_07_mortal_fow_blocks_unknown_and_hidden_before_hostility() -> TestRes {
    let mut host = build_rank_challenge_host()?;
    add_visible_place(host.db_mut(), 2, "Distant Town", false);
    add_visible_place(host.db_mut(), 99, "Secret Grotto", true);
    if let Some(p) = host.db_mut().people.get_mut(pid(15)) {
        p.location_id = Some("l2".to_owned());
        p.attitude = Some(json!(-60));
        p.met_player = None;
    }
    if let Some(p) = host.db_mut().people.get_mut(pid(16)) {
        p.location_id = Some("l99".to_owned());
        p.met_player = Some(true);
    }
    let view = query_rankings(&mut host)?;
    for id in ["p15", "p16"] {
        let row = view
            .rows
            .iter()
            .find(|r| r.person_id == id)
            .ok_or("missing row")?;
        assert_eq!(row.can_challenge_for_rank, Some(false), "{id}");
        assert_eq!(
            row.challenge_reason.as_deref(),
            Some("opponent_unknown"),
            "{id}"
        );
        let rep = post_cmd(
            &mut host,
            Command::ChallengeForRank {
                target_id: id.to_owned(),
            },
        )?;
        assert!(matches!(rep, Reply::Error { ref error } if error.code == "opponent_unknown"));
    }
    Ok(())
}

/// `REG-W5AR8-08` (`R8-P1-03`): pre-`S8b_ties` dirty capture survives `#28 S8b_ties` draining
/// `hook_dirty_people`, and `"provisional"` ratings are prioritized in Tier 4.
#[test]
fn reg_w5ar8_08_dirty_survives_s8b_and_provisional_prioritized() -> TestRes {
    let gd = shared_gd()?;
    // (a) Unit test: "provisional" p9 sits in Tier 4 ahead of rated peers.
    let mut db = WorldDb::new();
    let mut panel = Vec::new();
    for n in 1..=60_u32 {
        let (id, rec) = make_person(n, &format!("Npc_{n:03}"), 2, 40.0 + f64::from(n));
        db.upsert_person(id, rec);
        panel.push(id);
        if n == 9 {
            insert_rating(&mut db, id, 100.0, 2, "provisional", 2);
        } else {
            // Non-fresh at `abs_s = 4801` so deleting `"provisional"` from Tier 4 lets Tier 5
            // place `p1` at index 0 instead of `p9`.
            insert_rated_fresh(&mut db, id, 15_000.0 - f64::from(n) * 50.0, 2, 4000);
        }
    }
    let batch = select_live_ratings_batch_ids_with_dirty(
        &db,
        &gd,
        &panel,
        4801,
        1,
        false,
        &BTreeSet::new(),
    );
    assert_eq!(batch.first().copied(), Some(pid(9)));

    // (b) Live `SimHost` tick: hook-dirty rated NPC survives `#28 S8b_ties` drain into Step 7.
    let (session, mut wdb) = generate_world(&gd, 8308, &WorldGenOptions::default())?;
    let living_npcs: Vec<(PersonId, i64)> = wdb
        .living()
        .iter()
        .copied()
        .filter_map(|id| {
            wdb.people
                .get(id)
                .filter(|p| p.alive && !p.is_beast && !p.is_player)
                .map(|p| (id, p.realm_index))
        })
        .collect();
    let (target, _) = living_npcs.first().copied().ok_or("no living npc")?;
    // Rate every living NPC freshly at Turn 0 so only `target`'s pre-`S8b_ties` `hook_dirty` flag
    // can pull it past the fresh-panel cooldown into Step 7's batch.
    for (npc_id, npc_realm) in living_npcs {
        insert_rated_fresh(
            &mut wdb,
            npc_id,
            12_000.0,
            npc_realm,
            WORLD_START_YEAR as i64 * 4,
        );
    }
    wdb.mark_hook_dirty(target);
    let mut host = SimHost::new(8308);
    host.attach_game_data(Arc::clone(&gd));
    let rng_state = session.rng_state.parse::<u64>().unwrap_or(8308);
    host.install_world_state(WORLD_START_YEAR, 0, 8308, rng_state, wdb, false);
    *host.session_mut() = session;
    let _ = host.step_with_observer(false, "cultivate", None);
    let target_s = target.to_string();
    assert!(
        !host.db().hook_dirty_snapshot().contains(&target),
        "S8b_ties must drain hook_dirty for {target_s}"
    );
    assert!(
        host.session()
            .rating_pending
            .panels
            .iter()
            .any(|p| p.id == target_s),
        "hook-dirty {target_s} must survive #28 S8b_ties drain into rating_pending.panels"
    );
    Ok(())
}

/// `REG-W5AR8-09` (`R8-P1-04`): fair `2★` rotation covers all 32/32 NPCs; canonical schema keys
/// (`"npc"`, `"pid"`, `"target_id"`, `"star_level"`, string stars, `0` removal, no unwatched inject).
#[test]
fn reg_w5ar8_09_watchlist_rotation_covers_32_and_schema_hygiene() -> TestRes {
    let gd = shared_gd()?;
    // (a) 32 2★ watched NPCs (`p101..=p132`, low rating) + 60 higher-rated non-fresh distractors
    // (`p1..=p60`): only the Tier-2 prefix may satisfy full 32/32 rotation coverage.
    let mut db = WorldDb::new();
    let mut panel = Vec::new();
    for n in 1..=60_u32 {
        let (id, rec) = make_person(n, &format!("Dist_{n:02}"), 2, 40.0 + f64::from(n));
        db.upsert_person(id, rec);
        panel.push(id);
        insert_rated_fresh(&mut db, id, 20_000.0 - f64::from(n) * 10.0, 2, 4000);
    }
    for n in 101..=132_u32 {
        let (id, rec) = make_person(n, &format!("Vip_{n:03}"), 2, 40.0 + f64::from(n));
        db.upsert_person(id, rec);
        panel.push(id);
        insert_rated_fresh(&mut db, id, 1_000.0 - f64::from(n - 100) * 10.0, 2, 4000);
    }
    set_sandbox_latched(&mut db, true);
    if let Some(obs) = db.world.w_observer_state.as_mut() {
        obs.insert(
            "watchlist_npcs".to_owned(),
            json!(
                (101..=132)
                    .map(|n| json!({"pid": format!("p{n}"), "star_level": 2}))
                    .collect::<Vec<_>>()
            ),
        );
    }
    let mut seen_all = BTreeSet::new();
    for step in 0..8_i64 {
        let batch = select_live_ratings_batch_ids(&db, &gd, &panel, 4800 + step * 4, 4, true);
        for p in batch.iter().take_while(|p| (101..=132).contains(&p.get())) {
            seen_all.insert(p.get());
        }
    }
    assert_eq!(seen_all.len(), 32, "rotation must cover all 32 2★ NPCs");

    // (b) Schema hygiene: "npc"/"target_id"/"star_level", explicit 1★ override, string "1",
    // 0 removal, and unwatched rejection — isolated against 56 higher-rated non-fresh distractors.
    let mut db2 = WorldDb::new();
    let mut panel2 = Vec::new();
    for n in (1..=3_u32).chain(5..=9).chain(51..=98) {
        let (id, rec) = make_person(n, &format!("D_{n}"), 2, 40.0);
        db2.upsert_person(id, rec);
        panel2.push(id);
        insert_rated_fresh(&mut db2, id, 20_000.0, 2, 4000);
    }
    for n in [4_u32, 10, 20, 30, 50, 99] {
        let (id, mut rec) = make_person(n, &format!("S_{n}"), 2, 40.0);
        if n == 4 {
            rec.observer_watched = Some(true);
        }
        db2.upsert_person(id, rec);
        panel2.push(id);
        insert_rated_fresh(&mut db2, id, 1_000.0, 2, 4000);
    }
    let mut obs2 = OrdMap::new();
    obs2.insert("id".to_owned(), json!("w_observer_state"));
    obs2.insert("sandbox_latched".to_owned(), json!(true));
    obs2.insert(
        "watched_targets".to_owned(),
        json!({"p10": "person", "p20": "npc", "p50": "npc"}),
    );
    obs2.insert(
        "watchlist_npcs".to_owned(),
        json!([{"target_id": "p20", "star_level": 1}, "p30"]),
    );
    obs2.insert(
        "watchlist_stars".to_owned(),
        json!({"p99": 2, "p30": "1", "p4": 0}),
    );
    db2.world.w_observer_state = Some(obs2);
    let b2 = select_live_ratings_batch_ids(&db2, &gd, &panel2, 4800, 4, true);
    assert_eq!(
        &b2[0..4],
        &[pid(10), pid(50), pid(20), pid(30)],
        "expected 2★ [p10, p50] then 1★ [p20, p30], got {b2:?}"
    );
    assert_eq!(
        b2.get(4).copied(),
        Some(pid(1)),
        "first non-watched distractor p1 must follow Tier 2, got {b2:?}"
    );
    assert!(
        !b2[0..5].contains(&pid(4)) && !b2[0..5].contains(&pid(99)),
        "0-starred p4 and unwatched p99 must not enter Tier 2: {b2:?}"
    );
    Ok(())
}

/// `REG-W5AR8-10` (`R8-P1-05`): default Observer budget (`2,400`, `share = 0.65`, `panel = 1,560`)
/// caps selection cleanly (`<= 20`) and admits `>= 1` fighter from every non-empty tier.
#[test]
fn reg_w5ar8_10_wave_budget_prevents_tier_starvation() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::new();
    let mut panel = Vec::new();
    // 1..=16: Realm-3 2★ watched, 17..=24: god-touched, 25..=32: stale dirty,
    // 33..=57: Realm-2..4 top-50 (rated old), 58..=107: tail (rated old).
    for n in 1..=107_u32 {
        let realm = if n <= 32 { 3 } else { 2 + (n % 3) as i64 };
        let (id, mut rec) = make_person(n, &format!("W_{n:03}"), realm, 40.0 + f64::from(n));
        if (17..=24).contains(&n) {
            rec.extras.insert("divine_touched".to_owned(), json!(true));
        }
        db.upsert_person(id, rec);
        panel.push(id);
        let state = if (25..=32).contains(&n) {
            "stale"
        } else {
            "rated"
        };
        let base = if (33..=57).contains(&n) {
            30_000.0 - f64::from(n) * 10.0
        } else {
            10_000.0 - f64::from(n) * 10.0
        };
        insert_rated_fresh(
            &mut db,
            id,
            base,
            realm,
            if state == "stale" { 4800 } else { 4000 },
        );
        if let Some(rec_r) = db.ratings.get_mut(&id.to_string()) {
            rec_r.state = Some(state.to_owned());
        }
    }
    let mut obs = OrdMap::new();
    obs.insert("id".to_owned(), json!("w_observer_state"));
    obs.insert("sandbox_latched".to_owned(), json!(true));
    obs.insert(
        "watchlist_npcs".to_owned(),
        json!((1..=16).map(|n| format!("p{n}")).collect::<Vec<_>>()),
    );
    db.world.w_observer_state = Some(obs);

    let chosen = select_live_ratings_batch_ids(&db, &gd, &panel, 4800, 4, true);
    assert!(
        chosen.len() <= 20,
        "expected <= 20 selected, got {}",
        chosen.len()
    );
    assert!(
        chosen.iter().any(|p| (1..=16).contains(&p.get())),
        "watched tier starved"
    );
    assert!(
        chosen.iter().any(|p| (17..=24).contains(&p.get())),
        "god tier starved"
    );
    assert!(
        chosen.iter().any(|p| (25..=32).contains(&p.get())),
        "dirty tier starved"
    );
    assert!(
        chosen.iter().any(|p| (33..=57).contains(&p.get())),
        "top50 tier starved"
    );
    assert!(
        chosen.iter().any(|p| (58..=107).contains(&p.get())),
        "tail tier starved"
    );

    // Verify `run_season_batch_with_meta` with default 1,560 panel budget completes >= 1 per tier.
    let ladder = build_static_ratings_ladder(&gd).ok_or("ladder")?;
    let mut profiles = Vec::new();
    let mut panel_jobs = Vec::new();
    for &id in &chosen {
        let prof = Profile {
            realm: db
                .people
                .get(id)
                .map_or(3, |p| p.realm_index.clamp(0, 4) as usize),
            m: 12.0,
            n_body: 4.0,
            n_qi: 4.0,
            ward_pts: 1200.0,
            drain: 0.8,
            block: 18.0,
            stage_mult: 1.0,
            ..Profile::default()
        };
        panel_jobs.push(PanelJobIn {
            profile: prof.clone(),
            id: id.to_string(),
            realm: prof.realm,
            warm: false,
            start_k: 0,
            coarse: false,
            counts: Vec::new(),
        });
        profiles.push(prof);
    }
    let batch = SeasonBatchInput {
        season: 4800,
        game_seed: 8310,
        constants: sim_combat::types::Constants::default(),
        ladder,
        profiles,
        pair_jobs: Vec::new(),
        panel_jobs,
        knobs: PanelKnobs {
            warm_step: 16,
            cold_step: 64,
            probe_fights: 8,
            coarse_probe_fights: 4,
            coarse_bracket: 32,
            prior_games: 1.0,
        },
        budget: RatingBudgetConfig {
            live_budget: 2_400,
            stress_budget: 6_000,
        },
        stress_mode: false,
    };
    let res = run_season_batch_with_meta(&batch, 0.65, &OrdMap::new());
    let done: BTreeSet<u32> = res
        .panel_ids
        .iter()
        .zip(res.panel_outputs.iter())
        .filter(|(_, out)| out.completed)
        .filter_map(|(id, _)| id.parse::<PersonId>().ok().map(|p| p.get()))
        .collect();
    assert!(
        done.iter().any(|id| (1..=16).contains(id)),
        "completed watched missing: {done:?}"
    );
    assert!(
        done.iter().any(|id| (17..=24).contains(id)),
        "completed god missing: {done:?}"
    );
    assert!(
        done.iter().any(|id| (25..=32).contains(id)),
        "completed dirty missing: {done:?}"
    );
    assert!(
        done.iter().any(|id| (33..=57).contains(id)),
        "completed top50 missing: {done:?}"
    );
    assert!(
        done.iter().any(|id| (58..=107).contains(id)),
        "completed tail missing: {done:?}"
    );
    Ok(())
}
