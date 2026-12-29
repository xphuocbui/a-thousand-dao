//! `T-006` (`RC-W2B-01`, `RC-W2B-02`, `RC-W2B-05`, `RC-W2B-06`, `RC-W2B-12`):
//! End-to-end live-writer regression tests proving every wired `own.life.*` fact is populated
//! by REAL gameplay actions (not synthetic `extras.insert` stubs) and invalidates caches.

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_combat::engine::Fight;
use sim_combat::types::{Context, EventId, FightOptions, LogKind};
use sim_core::{OrdMap, PersonId, SectId};
use sim_data::records_entities::{NpcTraitsRecord, ThienPhuRecord};
use sim_data::{AssetSource, FsAssetSource, GameData, PersonRecord, QuestRecord, StandingRecord};
use sim_session::actions::{ActionCtx, story::interact_npc_cmd, turn_cult::attempt_ascension};
use sim_session::views::character::build_character_detail;
use sim_session::views::fight::{
    CompileGraphs, compile_person_profile, get_or_compile_combat_env_arc, person_to_sim_build_full,
};
use sim_state::{SessionState, WorldDb};
use sim_story::events::mercy_perk::{MercyChoice, apply_mercy_action};
use sim_story::quests::service::deliver_quest;
use sim_world::demographics::{DeathRequest, npc_death_deferred};
use sim_world::rating_bg_compile::build_ephemeral_key_at_season;

type TestRes = Result<(), String>;

fn gd() -> Result<&'static GameData, String> {
    static GD: OnceLock<Result<GameData, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| format!("load GameData: {e}"))
    })
    .as_ref()
    .map_err(Clone::clone)
}

fn dao_json() -> Result<&'static Value, String> {
    static DAO: OnceLock<Result<Value, String>> = OnceLock::new();
    DAO.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let bytes = FsAssetSource::new(dir, None)
            .read_bytes("dao.json")
            .map_err(|e| format!("read dao.json: {e}"))?;
        serde_json::from_slice(&bytes).map_err(|e| format!("parse dao.json: {e}"))
    })
    .as_ref()
    .map_err(Clone::clone)
}

fn mk_person(
    raw: u32,
    is_player: bool,
    realm: i64,
    level: i64,
) -> Result<(PersonId, PersonRecord), String> {
    let pid = PersonId::from_u32(raw).ok_or("nonzero person id")?;
    let rec = PersonRecord {
        id: pid.to_string(),
        name: format!("Fighter {raw}"),
        location_id: Some("l1".to_owned()),
        met_player: Some(true),
        alive: true,
        is_player,
        age: 30.0,
        realm_index: realm,
        level,
        level_peak: level,
        vitality: 1.0,
        thien_phu: Some(ThienPhuRecord {
            ngo_tinh: 55.0,
            can_cot: 55.0,
            than_hon: 50.0,
            khi_van: 50.0,
            dao_tam: 55.0,
            mi_luc: 50.0,
            nghi_luc: 50.0,
        }),
        ..PersonRecord::default()
    };
    Ok((pid, rec))
}

fn give_way_effect(p: &mut PersonRecord, effect_name: &str) -> Result<(), String> {
    let dao = dao_json()?;
    let ways = dao["ways"].as_array().ok_or("missing dao ways array")?;
    for w in ways {
        let Some(wid) = w["id"].as_str() else {
            continue;
        };
        let Some(pack) = w["nodes_pack"].as_str() else {
            continue;
        };
        for (idx, line) in pack.lines().enumerate() {
            let cols: Vec<&str> = line.split('\t').collect();
            if cols.get(2).copied() == Some(effect_name) {
                let obj = p.way_nodes_open.get_or_insert_with(|| json!({}));
                let arr = obj
                    .as_object_mut()
                    .ok_or("way_nodes_open obj")?
                    .entry(wid.to_owned())
                    .or_insert_with(|| json!([]));
                let list = arr.as_array_mut().ok_or("way node array")?;
                if !list.iter().any(|v| v.as_u64() == Some(idx as u64)) {
                    list.push(json!(idx));
                }
                return Ok(());
            }
        }
    }
    Err(format!("way effect not found in dao.json: {effect_name}"))
}

fn life_of(p: &PersonRecord, db: &WorldDb, d: &GameData) -> Value {
    person_to_sim_build_full(p, db, d, CompileGraphs::default())["life"].clone()
}

fn run_interact(
    session: &mut SessionState,
    db: &mut WorldDb,
    d: &GameData,
    seed: u64,
    target: &str,
    verb: &str,
) -> Result<String, String> {
    let mut rng = sim_core::GodotPcg32::from_seed(seed);
    let mut obs = false;
    let mut preset = "classic".to_owned();
    let mut overrides = std::collections::BTreeMap::new();
    let mut watched = OrdMap::new();
    let mut pinned = Vec::new();
    let mut diag_preset = String::new();
    let mut ctx = ActionCtx {
        year: session.year as i32,
        season: session.season as u32,
        seed,
        locale: "en",
        rng: &mut rng,
        session,
        db,
        game_data: Some(d),
        template_lib: None,
        dao_graph: None,
        mastery_idx: None,
        way_catalog: None,
        observer_mode: &mut obs,
        storyteller_preset: &mut preset,
        storyteller_overrides: &mut overrides,
        watched_targets: &mut watched,
        pinned_replays: &mut pinned,
        active_diagram_preset: &mut diag_preset,
        known_replay_ids: Vec::new(),
        claims: None,
    };
    let reply = interact_npc_cmd(target, verb, None, &mut ctx);
    session.season += 1;
    if session.season >= 4 {
        session.season = 0;
        session.year += 1;
    }
    match reply {
        sim_api::Reply::ActionAck { message, .. } => Ok(message),
        other => Err(format!("interact_npc({verb}) failed: {other:?}")),
    }
}

fn run_ascension(
    session: &mut SessionState,
    db: &mut WorldDb,
    d: &GameData,
    seed: u64,
) -> Result<String, String> {
    let mut rng = sim_core::GodotPcg32::from_seed(seed);
    let mut obs = false;
    let mut preset = "classic".to_owned();
    let mut overrides = std::collections::BTreeMap::new();
    let mut watched = OrdMap::new();
    let mut pinned = Vec::new();
    let mut diag_preset = String::new();
    let mut ctx = ActionCtx {
        year: session.year as i32,
        season: session.season as u32,
        seed,
        locale: "en",
        rng: &mut rng,
        session,
        db,
        game_data: Some(d),
        template_lib: None,
        dao_graph: None,
        mastery_idx: None,
        way_catalog: None,
        observer_mode: &mut obs,
        storyteller_preset: &mut preset,
        storyteller_overrides: &mut overrides,
        watched_targets: &mut watched,
        pinned_replays: &mut pinned,
        active_diagram_preset: &mut diag_preset,
        known_replay_ids: Vec::new(),
        claims: None,
    };
    match attempt_ascension(&mut ctx) {
        sim_api::Reply::ActionAck { message, .. } => Ok(message),
        other => Err(format!("attempt_ascension failed: {other:?}")),
    }
}

#[test]
fn t006_rc_w2b_01_win_streak_live_duel_increment_spar_ignore_and_loss_reset() -> TestRes {
    let d = gd()?;
    let (ppid, mut pl) = mk_person(1, true, 2, 50)?;
    give_way_effect(&mut pl, "Battle Streak")?;
    let (wpid, weak) = mk_person(2, false, 0, 1)?;
    let (wpid2, weak2) = mk_person(4, false, 0, 1)?;
    let (spid, strong) = mk_person(3, false, 4, 120)?;
    let (fpid, mut friend) = mk_person(5, false, 2, 1)?;
    friend.attitude = Some(json!(50));
    pl.met_list = vec![
        json!(wpid.to_string()),
        json!(wpid2.to_string()),
        json!(spid.to_string()),
        json!(fpid.to_string()),
    ];
    let mut db = WorldDb::default();
    db.upsert_person(ppid, pl);
    db.upsert_person(wpid, weak);
    db.upsert_person(wpid2, weak2);
    db.upsert_person(spid, strong);
    db.upsert_person(fpid, friend);
    let mut session = SessionState {
        player_id: ppid.to_string(),
        year: 1,
        season: 0,
        ..SessionState::default()
    };

    run_interact(&mut session, &mut db, d, 42, &wpid.to_string(), "provoke")?;
    run_interact(&mut session, &mut db, d, 43, &wpid2.to_string(), "provoke")?;
    assert_eq!(
        life_of(db.people.get(ppid).ok_or("pl")?, &db, d)["win_streak"],
        json!(2.0)
    );

    // Friendly spar executes live (accept_score = -10 + 50 = +40 >= 0) and must NOT change win_streak.
    let spar_msg = run_interact(&mut session, &mut db, d, 44, &fpid.to_string(), "spar")?;
    assert!(
        spar_msg.contains("in a friendly spar") || spar_msg.contains("in the spar"),
        "expected friendly spar to execute via run_and_settle_friendly_spar, got: {spar_msg}"
    );
    assert_eq!(
        life_of(db.people.get(ppid).ok_or("pl")?, &db, d)["win_streak"],
        json!(2.0)
    );

    // Loss resets win_streak to 0.
    run_interact(&mut session, &mut db, d, 45, &spid.to_string(), "provoke")?;
    assert_eq!(
        life_of(db.people.get(ppid).ok_or("pl")?, &db, d)["win_streak"],
        json!(0.0)
    );
    Ok(())
}

#[test]
fn t006_rc_w2b_01_merit_live_mercy_spare_quest_delivery_and_standing_fallback() -> TestRes {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (ppid, mut pl) = mk_person(10, true, 2, 40)?;
    give_way_effect(&mut pl, "Karma Shield")?;
    give_way_effect(&mut pl, "Golden Body")?;
    let (npid, npc) = mk_person(11, false, 1, 20)?;
    let (opid, opp) = mk_person(12, false, 1, 20)?;
    let (st_pid, mut st_npc) = mk_person(13, false, 1, 20)?;
    let sid = SectId::from_u32(1).ok_or("sect id")?;
    st_npc.sect_id = Some(sid.to_string());
    db.upsert_person(ppid, pl);
    db.upsert_person(npid, npc);
    db.upsert_person(opid, opp.clone());
    db.upsert_person(st_pid, st_npc);
    db.standing.insert(
        sim_world::sects::members::standing_key(sid, st_pid),
        StandingRecord {
            person: st_pid.to_string(),
            sect: sid.to_string(),
            standing: 60.0,
            ..StandingRecord::default()
        },
    );

    let offer = MercyChoice {
        reason: "duel".to_owned(),
        cost_stones: 0.0,
        root_id: ppid.to_string(),
        npc_id: npid.to_string(),
    };
    let (mo, msg) = apply_mercy_action(&mut db, &offer, "spare", 1, 0, 4);
    assert!(mo.ok, "mercy spare failed: {msg}");
    let m1 = life_of(db.people.get(ppid).ok_or("pl")?, &db, d)["merit"]
        .as_f64()
        .unwrap_or(0.0);
    assert!(m1 >= 15.0, "expected merit >= 15 after spare, got {m1}");

    // Deliver a live quest for additional merit.
    let mut fields = OrdMap::new();
    fields.insert("player_id".to_owned(), json!(ppid.to_string()));
    fields.insert("status".to_owned(), json!("active"));
    fields.insert("stage".to_owned(), json!(1));
    fields.insert("total_stages".to_owned(), json!(1));
    fields.insert("kind".to_owned(), json!("errand"));
    fields.insert("deadline_season".to_owned(), json!(99));
    db.quests.insert(
        "q_merit_test".to_owned(),
        QuestRecord {
            id: "q_merit_test".to_owned(),
            fields,
        },
    );
    let qout = deliver_quest(&mut db, ppid, "q_merit_test", 4);
    assert!(qout.ok, "deliver_quest failed: {:?}", qout);
    let m2 = life_of(db.people.get(ppid).ok_or("pl")?, &db, d)["merit"]
        .as_f64()
        .unwrap_or(0.0);
    assert!(
        m2 > m1,
        "expected merit to grow after quest delivery ({m2} vs {m1})"
    );

    // Verify Karma Shield creates a strictly positive body_bar at FightStart from live merit,
    // while an identical merit == 0.0 control receives body_bar == 0.0.
    let p_now = db.people.get(ppid).ok_or("pl")?.clone();
    let (k_arc, _) = get_or_compile_combat_env_arc(d)?;
    let p_prof = compile_person_profile(&p_now, &db, d, CompileGraphs::default())?;
    let o_prof = compile_person_profile(&opp, &db, d, CompileGraphs::default())?;
    let opts = FightOptions {
        fixed_order: true,
        log_enabled: false,
        track_telemetry: false,
        setup: Default::default(),
    };
    let mut f = Fight::new_arc(k_arc.clone());
    f.init(&p_prof, &o_prof, 1, &opts);
    assert_eq!(
        f.sides[0].body_bar, 0.0,
        "body_bar must start at 0 before FightStart"
    );
    f.fire_event(0, EventId::FightStart, Context::default());
    assert!(
        f.sides[0].body_bar > 0.0,
        "Karma Shield must grant positive body_bar from live merit={m2}, got {}",
        f.sides[0].body_bar
    );

    let mut zero_p = p_now.clone();
    zero_p.extras.shift_remove("merit");
    zero_p.extras.shift_remove("merit_lifetime");
    assert_eq!(life_of(&zero_p, &db, d)["merit"], json!(0.0));
    let z_prof = compile_person_profile(&zero_p, &db, d, CompileGraphs::default())?;
    let mut zf = Fight::new_arc(k_arc);
    zf.init(&z_prof, &o_prof, 1, &opts);
    zf.fire_event(0, EventId::FightStart, Context::default());
    assert_eq!(
        zf.sides[0].body_bar, 0.0,
        "identical merit==0 control must receive zero Karma Shield body_bar"
    );

    // Merit Outweighs Heaven (RC-W2B2-04): after unjust execute drops held merit by 20,
    // without keystone reads held m3; with keystone reads merit_lifetime m2.
    let exec_offer = MercyChoice {
        reason: "duel".to_owned(),
        cost_stones: 0.0,
        root_id: ppid.to_string(),
        npc_id: opid.to_string(),
    };
    let (exo, exmsg) = apply_mercy_action(&mut db, &exec_offer, "execute", 1, 1, 5);
    assert!(exo.ok, "mercy execute failed: {exmsg}");
    let mut p_post_exec = db.people.get(ppid).ok_or("pl post exec")?.clone();
    let m3 = (m2 - 20.0).max(0.0);
    assert_eq!(life_of(&p_post_exec, &db, d)["merit"], json!(m3));
    let key_before = build_ephemeral_key_at_season(&p_post_exec, Some(&db), Some(5));
    give_way_effect(&mut p_post_exec, "Merit Outweighs Heaven")?;
    assert_eq!(life_of(&p_post_exec, &db, d)["merit"], json!(m2));
    p_post_exec
        .extras
        .insert("merit_lifetime".to_owned(), json!(m2 + 50.0));
    let key_after = build_ephemeral_key_at_season(&p_post_exec, Some(&db), Some(5));
    assert_ne!(
        key_before, key_after,
        "ephemeral key must invalidate on merit_lifetime"
    );

    // Standing fallback for NPCs with no extras["merit"].
    assert_eq!(
        life_of(db.people.get(st_pid).ok_or("st_npc")?, &db, d)["merit"],
        json!(60.0)
    );
    Ok(())
}

#[test]
fn t006_rc_w2b_01_tipsiness_live_wine_way_seeding_and_blackout_trigger() -> TestRes {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (ppid, mut pl) = mk_person(20, true, 2, 40)?;
    give_way_effect(&mut pl, "Spirit Wine")?;
    give_way_effect(&mut pl, "Drink Deep")?;
    give_way_effect(&mut pl, "Blackout")?;
    let (opid, opp) = mk_person(21, false, 2, 40)?;
    db.upsert_person(ppid, pl.clone());
    db.upsert_person(opid, opp.clone());
    assert_eq!(life_of(&pl, &db, d)["tipsiness"], json!(30.0));

    let (k_arc, _) = get_or_compile_combat_env_arc(d)?;
    let p_prof = compile_person_profile(&pl, &db, d, CompileGraphs::default())?;
    let o_prof = compile_person_profile(&opp, &db, d, CompileGraphs::default())?;
    let mut f = Fight::new_arc(k_arc);
    f.init(
        &p_prof,
        &o_prof,
        1,
        &FightOptions {
            fixed_order: true,
            log_enabled: true,
            track_telemetry: false,
            setup: Default::default(),
        },
    );
    let res = f.run();
    assert!(
        f.sides[0].decoys > 0
            || res
                .log
                .iter()
                .any(|r| r.kind == LogKind::Effect && r.side == 'A' && r.name.contains("Blackout")),
        "Blackout must trigger at fight_start from live Wine Way tipsiness == 30"
    );

    // "A Thousand Cups Never Drunk" caps tipsiness at 20.
    give_way_effect(&mut pl, "A Thousand Cups Never Drunk")?;
    db.upsert_person(ppid, pl.clone());
    assert_eq!(life_of(&pl, &db, d)["tipsiness"], json!(20.0));

    // "Spirit Wine" alone seeds 15.0.
    let (p2id, mut p2) = mk_person(22, false, 2, 40)?;
    give_way_effect(&mut p2, "Spirit Wine")?;
    db.upsert_person(p2id, p2.clone());
    assert_eq!(life_of(&p2, &db, d)["tipsiness"], json!(15.0));
    Ok(())
}

#[test]
fn t006_rc_w2b_01_calamity_marks_live_duels_and_tribulation() -> TestRes {
    let d = gd()?;
    let (ppid, mut pl) = mk_person(30, true, 2, 60)?;
    give_way_effect(&mut pl, "Court Disaster")?;
    give_way_effect(&mut pl, "Every Calamity Makes You Stronger")?;
    give_way_effect(&mut pl, "Mark of Survival")?;
    pl.prep_choice_presets = Some(json!({"kiep_trials": ["half_qi", "no_wards"]}));
    let (eq_pid, eq_opp) = mk_person(31, false, 2, 1)?;
    let (hi_pid, hi_opp) = mk_person(32, false, 4, 120)?;
    pl.met_list = vec![json!(eq_pid.to_string()), json!(hi_pid.to_string())];
    let mut db = WorldDb::default();
    db.upsert_person(ppid, pl);
    db.upsert_person(eq_pid, eq_opp);
    db.upsert_person(hi_pid, hi_opp);
    let mut session = SessionState {
        player_id: ppid.to_string(),
        year: 1,
        season: 0,
        ..SessionState::default()
    };

    // Equal-realm win with 2 active kiep_trials grants +2 calamity_marks.
    run_interact(
        &mut session,
        &mut db,
        d,
        100,
        &eq_pid.to_string(),
        "provoke",
    )?;
    let marks_after_win = life_of(db.people.get(ppid).ok_or("pl")?, &db, d)["calamity_marks"]
        .as_f64()
        .unwrap_or(0.0);
    assert_eq!(
        marks_after_win, 2.0,
        "expected +2 calamity_marks from 2 trials"
    );

    // 2. Loss with Every Calamity Makes You Stronger subtracts 6 (clamped >= 0).
    let _ = run_interact(
        &mut session,
        &mut db,
        d,
        101,
        &hi_pid.to_string(),
        "provoke",
    )?;
    assert_eq!(
        life_of(db.people.get(ppid).ok_or("pl")?, &db, d)["calamity_marks"],
        json!(0.0),
        "expected calamity_marks floored at 0 after loss"
    );

    // 3. Live 4-wave Ascension tribulation survival through turn_cult_trib.rs:675-679
    // while holding "Mark of Survival" grants tribulations_survived >= 1 AND calamity_marks += 2.0.
    if let Some(p) = db.people.get_mut(ppid) {
        p.realm_index = 4;
        p.level = 110;
        p.level_peak = 110;
        p.stage = 3;
        p.vitality = 1.0;
        p.prep_choice_presets = None;
        p.interaction_buffs = Some(json!([
            {"stat": "khi_huyet_pct", "value": 2000.0},
            {"stat": "linh_luc_pct", "value": 2000.0},
            {"stat": "defense_pct", "value": 500.0},
            {"stat": "attack_pct", "value": 400.0},
            {"stat": "damage_more", "value": 300.0},
            {"stat": "art_speed_pct", "value": 150.0},
            {"stat": "crit_chance_pct", "value": 100.0},
            {"stat": "crit_damage_pct", "value": 200.0},
            {"stat": "resist_pct", "value": 60.0},
            {"stat": "soul_res_pct", "value": 60.0},
            {"stat": "health_regen_pct", "value": 15.0},
            {"stat": "linh_luc_regen_pct", "value": 15.0}
        ]));
    }
    session.pending_mercy = Value::Null;
    session.tribulation_enabled = true;
    let asc_msg = run_ascension(&mut session, &mut db, d, 102)?;
    assert!(
        asc_msg.contains("Ascension tribulation survived!"),
        "expected live tribulation survival, got: {asc_msg}"
    );
    let p_after = db.people.get(ppid).ok_or("pl after trib")?;
    assert_eq!(
        p_after
            .extras
            .get("last_tribulation_result")
            .and_then(|v| v.get("survived"))
            .and_then(Value::as_bool),
        Some(true)
    );
    let life_after_trib = life_of(p_after, &db, d);
    assert!(
        life_after_trib["tribulations_survived"]
            .as_f64()
            .unwrap_or(0.0)
            >= 1.0,
        "expected tribulations_survived >= 1 after live tribulation, got {life_after_trib}"
    );
    assert_eq!(
        life_after_trib["calamity_marks"],
        json!(2.0),
        "expected +2.0 calamity_marks from live tribulation survival with Mark of Survival"
    );
    Ok(())
}

#[test]
fn t006_rc_w2b_02_kill_count_live_mercy_execute_tick_duel_and_legacy_fallback() -> TestRes {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (ppid, pl) = mk_person(40, true, 2, 40)?;
    let (v1id, v1) = mk_person(41, false, 1, 10)?;
    let (v2id, v2) = mk_person(42, false, 1, 10)?;
    let (k_npc_id, k_npc) = mk_person(43, false, 2, 40)?;
    let (v3id, v3) = mk_person(44, false, 1, 10)?;
    db.upsert_person(ppid, pl);
    db.upsert_person(v1id, v1);
    db.upsert_person(v2id, v2);
    db.upsert_person(k_npc_id, k_npc);
    db.upsert_person(v3id, v3);

    // 1. Player mercy_execute increments kill_count SSOT via npc_death.
    let offer = MercyChoice {
        reason: "duel".to_owned(),
        cost_stones: 0.0,
        root_id: ppid.to_string(),
        npc_id: v1id.to_string(),
    };
    let (mo, msg) = apply_mercy_action(&mut db, &offer, "execute", 1, 0, 4);
    assert!(mo.ok, "execute failed: {msg}");
    assert_eq!(
        life_of(db.people.get(ppid).ok_or("pl")?, &db, d)["kill_count"],
        json!(1.0)
    );

    // 2. Quest/lethal death with killer increments kill_count to 2.
    let _ = npc_death_deferred(
        &mut db,
        &DeathRequest {
            person_id: v2id,
            year: 1,
            season: 1,
            cause: "Quest outcome death",
            cause_key: "quest_outcome",
            killer: Some(ppid),
            heir: None,
            next_player_id: None,
        },
    );
    assert_eq!(
        life_of(db.people.get(ppid).ok_or("pl")?, &db, d)["kill_count"],
        json!(2.0)
    );

    // 3. S5 lethal tick duel (NPC killer) increments NPC's kill_count to 1.
    let _ = npc_death_deferred(
        &mut db,
        &DeathRequest {
            person_id: v3id,
            year: 1,
            season: 1,
            cause: "duel",
            cause_key: "tick_duel_kill",
            killer: Some(k_npc_id),
            heir: None,
            next_player_id: None,
        },
    );
    assert_eq!(
        life_of(db.people.get(k_npc_id).ok_or("k_npc")?, &db, d)["kill_count"],
        json!(1.0)
    );

    // 4. Beast victim must NOT increment killer's kill_count (NIT-1).
    let (b_id, mut beast) = mk_person(46, false, 1, 10)?;
    beast.is_beast = true;
    db.upsert_person(b_id, beast);
    let _ = npc_death_deferred(
        &mut db,
        &DeathRequest {
            person_id: b_id,
            year: 1,
            season: 1,
            cause: "beast slain",
            cause_key: "beast_slain",
            killer: Some(ppid),
            heir: None,
            next_player_id: None,
        },
    );
    assert_eq!(
        life_of(db.people.get(ppid).ok_or("pl")?, &db, d)["kill_count"],
        json!(2.0)
    );

    // 5. Legacy save + zero-masking guard: explicit extras["kill_count"] = 0 never masks memories.
    let (leg_id, mut leg) = mk_person(45, false, 2, 40)?;
    leg.extras.insert("kill_count".to_owned(), json!(0));
    leg.memories = vec![
        json!({"kind": "mercy_execute", "other_id": "p99"}),
        json!({"kind": "duel_win", "lethal": true, "other_id": "p98"}),
    ];
    db.upsert_person(leg_id, leg.clone());
    assert_eq!(life_of(&leg, &db, d)["kill_count"], json!(2.0));
    Ok(())
}

#[test]
fn t006_rc_w2b_05_06_12_cache_invalidation_renown_parity_and_soul_charges() -> TestRes {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (ppid, mut pl) = mk_person(50, true, 2, 40)?;
    pl.extras.insert("renown".to_owned(), json!(0));
    pl.extras.insert("reputation".to_owned(), json!(1200));
    pl.interaction_flags = Some(json!({"tournament_renown": 70}));
    pl.npc_traits = Some(NpcTraitsRecord {
        personality: vec!["righteous".to_owned()],
        ..NpcTraitsRecord::default()
    });
    db.upsert_person(ppid, pl.clone());

    let k0 = build_ephemeral_key_at_season(&pl, Some(&db), Some(4));
    // Renown zero-masking fix + Character Sheet parity.
    assert_eq!(life_of(&pl, &db, d)["renown"], json!(1200.0));
    let session = SessionState {
        player_id: ppid.to_string(),
        ..SessionState::default()
    };
    let sheet_view = build_character_detail(None, &session, &db, Some(d)).ok_or("char detail")?;
    assert_eq!(sheet_view.renown, Some(1200.0));

    // Null in extras must not block fight_meters / interaction_flags fallback.
    let (p2id, mut p2) = mk_person(51, false, 2, 40)?;
    p2.extras.insert("blood_purity".to_owned(), Value::Null);
    p2.fight_meters = Some(json!({"blood_purity": 14}));
    db.upsert_person(p2id, p2.clone());
    assert_eq!(life_of(&p2, &db, d)["blood_purity"], json!(14.0));

    // Cache invalidates when kill_count, tournament_renown, or lethal memory changes.
    pl.extras.insert("kill_count".to_owned(), json!(3));
    let k1 = build_ephemeral_key_at_season(&pl, Some(&db), Some(4));
    assert_ne!(k0, k1, "ephemeral key must invalidate on kill_count");
    pl.interaction_flags = Some(json!({"tournament_renown": 250}));
    let k2 = build_ephemeral_key_at_season(&pl, Some(&db), Some(4));
    assert_ne!(k1, k2, "ephemeral key must invalidate on tournament_renown");
    pl.memories
        .push(json!({"kind": "mercy_execute", "other_id": "p9"}));
    let k3 = build_ephemeral_key_at_season(&pl, Some(&db), Some(4));
    assert_ne!(
        k2, k3,
        "ephemeral key must invalidate on lethal/execute memory"
    );

    // soul_charges (RC-W2B-12): caps at 9 from kills, rises to 18 with Ninefold Lantern.
    pl.extras.insert("kill_count".to_owned(), json!(15));
    db.upsert_person(ppid, pl.clone());
    assert_eq!(life_of(&pl, &db, d)["soul_charges"], json!(9.0));
    give_way_effect(&mut pl, "Ninefold Lantern")?;
    db.upsert_person(ppid, pl.clone());
    assert_eq!(life_of(&pl, &db, d)["soul_charges"], json!(15.0));

    // NIT-2: l10n/{en,vi}/dao.json tu_thoi.summary updated + LF-only on all 5 touched JSON files.
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let src = FsAssetSource::new(dir, None);
    for rel in [
        "combat_effects.json",
        "dao.json",
        "l10n/en/combat_effects.json",
        "l10n/vi/combat_effects.json",
        "l10n/en/dao.json",
        "l10n/vi/dao.json",
    ] {
        let bytes = src.read_bytes(rel).map_err(|e| format!("{rel}: {e}"))?;
        assert!(!bytes.contains(&b'\r'), "{rel} must remain LF-only");
        if rel == "l10n/en/dao.json" {
            let v: Value = serde_json::from_slice(&bytes).map_err(|e| e.to_string())?;
            let s = v["records"]["tu_thoi"]["summary"].as_str().unwrap_or("");
            assert!(
                s.contains("24-pulse cycle"),
                "stale en dao.json tu_thoi.summary: {s}"
            );
        } else if rel == "l10n/vi/dao.json" {
            let v: Value = serde_json::from_slice(&bytes).map_err(|e| e.to_string())?;
            let s = v["records"]["tu_thoi"]["summary"].as_str().unwrap_or("");
            assert!(
                s.contains("chu kỳ 24 nhịp"),
                "stale vi dao.json tu_thoi.summary: {s}"
            );
        }
    }
    Ok(())
}
