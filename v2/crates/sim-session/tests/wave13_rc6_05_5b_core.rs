//! Wave 13 Sub-Lane `5B` Mandatory Regression Suite — Core (`P0-01..P0-03`, `P1-01`, `P1-04`, `P1-10`).

use std::io::Read;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::Value;
use sim_api::{Command, Reply, U64Str, WireRequest};
use sim_core::{PersonId, SectId};
use sim_data::{FsAssetSource, GameData, MarketRecord, PersonRecord};
use sim_session::SimHost;
use sim_session::god_mode::{GodModeArgs, handle_rollback_divine_checkpoint};
use sim_session::ticker::{build_static_ratings_ladder, slice_gd_combat_ladders};
use sim_state::{Holder, MoneyCause, import_godot_json_save};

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

fn post_god_op(host: &mut SimHost, args: &GodModeArgs<'_>) -> TestRes<Reply> {
    post_cmd(
        host,
        Command::GodModeOp {
            op: args.op.to_owned(),
            target_id: args.target_id.map(str::to_owned),
            secondary_id: args.secondary_id.map(str::to_owned),
            amount: args.amount,
            text: args.text.map(str::to_owned),
            flag: args.flag,
            params: None,
        },
    )
}

fn count_dead_non_player_lt_nz(host: &SimHost) -> usize {
    let player_id = host.db().ledger.player_id();
    host.db()
        .people
        .iter()
        .filter(|&(pid, p)| {
            !p.alive
                && Some(pid) != player_id
                && host.db().ledger.balance(&Holder::Npc(pid)).abs() > 1e-6
        })
        .count()
}

/// `RC5B-P0-01`: 2 consecutive God Mode ops + post-TTD2 load rollback succeed with exact pre-op hash.
#[test]
fn god_mode_rollback_2_consecutive_ops_and_post_ttd2_load() -> TestRes {
    let mut host = load_y200_host(true)?;
    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;
    let target = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&pid| host.db().people.get(pid).is_some_and(|p| !p.is_beast))
        .expect("living npc")
        .to_string();

    // Op #1 -> records auto-checkpoint slot 1 at pre-Op-#1 hash.
    let pre_op1_hash = host.sim_hash();
    let r1 = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "grant_stones",
            target_id: Some(&target),
            amount: Some(250.0),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(r1, Reply::ActionAck { .. }), "op1 failed: {r1:?}");
    let hash_after_op1 = host.sim_hash();

    // Under the 4-season auto-checkpoint cooldown rule, a second same-season non-destructive op
    // preserves the existing anchor unless a manual save or destructive decree runs between them.
    let r_save = post_cmd(
        &mut host,
        Command::SaveDivineCheckpoint {
            label: Some("Post Op1".to_owned()),
        },
    )?;
    assert!(
        matches!(r_save, Reply::ActionAck { .. }),
        "manual save checkpoint failed: {r_save:?}"
    );
    assert_ne!(pre_op1_hash, hash_after_op1);

    // Op #2 -> Rollback must restore exact pre-Op-#2 hash (zero `checkpoint_hash_mismatch`).
    let r2 = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "grant_stones",
            target_id: Some(&target),
            amount: Some(500.0),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(r2, Reply::ActionAck { .. }), "op2 failed: {r2:?}");
    let rb = handle_rollback_divine_checkpoint(&mut host);
    assert!(
        matches!(rb, Reply::ActionAck { ref state_hash, .. } if *state_hash == U64Str::from_u64(hash_after_op1)),
        "rollback after 2nd consecutive op failed: {rb:?}"
    );
    assert_eq!(host.sim_hash(), hash_after_op1);

    // Save TTD2 after Op #1 -> LoadTtd2 into fresh host -> Op #3 -> Rollback succeeds.
    let b64 = match post_cmd(
        &mut host,
        Command::SaveToSlot {
            slot_id: "rb_test".to_owned(),
            label: "Post Op1".to_owned(),
        },
    )? {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => panic!("expected SaveSnapshot, got {other:?}"),
    };
    let mut fresh = SimHost::new(999);
    fresh.attach_game_data(shared_gd()?);
    let loaded = post_cmd(&mut fresh, Command::LoadTtd2 { base64_bytes: b64 })?;
    assert!(matches!(loaded, Reply::WorldSummary(_)), "load: {loaded:?}");
    let pre_op3_hash = fresh.sim_hash();
    let r3 = post_god_op(
        &mut fresh,
        &GodModeArgs {
            op: "grant_stones",
            target_id: Some(&target),
            amount: Some(100.0),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(r3, Reply::ActionAck { .. }), "op3 failed: {r3:?}");
    let rb3 = handle_rollback_divine_checkpoint(&mut fresh);
    assert!(
        matches!(rb3, Reply::ActionAck { ref state_hash, .. } if *state_hash == U64Str::from_u64(pre_op3_hash)),
        "rollback post-TTD2 load failed: {rb3:?}"
    );
    Ok(())
}

/// `RC5B-P0-02`: `combat_rankings.json` asymmetric ladder (`k_min = -256`, `k_max = 416`) centered at `k=0` index `256`.
#[test]
fn combat_rankings_ladder_centered_at_k0_index_256() -> TestRes {
    let gd = shared_gd()?;
    let (compact, c_lo, c_hi, r_div) =
        slice_gd_combat_ladders(&gd, 5, false).expect("compact ladder");
    assert_eq!(c_lo, -16);
    assert_eq!(c_hi, 16);
    assert_eq!(r_div, 32);
    let zero_off = (0 - c_lo) as usize;
    for r in 0..5 {
        let expected = gd.combat_rankings.anchors[r];
        let got = compact[r][zero_off];
        assert!(
            (got - expected).abs() < 1e-3,
            "realm {r} k=0 got {got}, expected anchor {expected}"
        );
    }
    let (full, f_lo, f_hi, _) = slice_gd_combat_ladders(&gd, 5, true).expect("full ladder");
    assert_eq!(f_lo, -256);
    assert_eq!(f_hi, 416);
    let full_zero_idx = (0 - f_lo) as usize;
    assert_eq!(full_zero_idx, 256);
    for r in 0..5 {
        let expected = gd.combat_rankings.anchors[r];
        let got = full[r][full_zero_idx];
        assert!(
            (got - expected).abs() < 1e-3,
            "full realm {r} k=0 got {got}, expected anchor {expected}"
        );
    }
    // RC14-5B-06 (`IC-W14-M3-03`): static ratings ladder uses full 673-rung range (`k in [-256, +416]`).
    let ladder = build_static_ratings_ladder(&gd).expect("static ladder");
    for r in 0..5 {
        assert_eq!(ladder.ladders[r].len(), 673);
        let expected = gd.combat_rankings.anchors[r];
        let got = ladder.ladders[r][full_zero_idx];
        assert!((got - expected).abs() < 1e-3);
    }
    Ok(())
}

/// `RC5B-P0-03`: `EndPlaythrough` & `FinalizeSandboxDeath` settle dead purse (`dead_non_player_lt_nz == 0`),
/// release beasts, guard living hosts on sandbox finalize, and guard `life_over` on `retire_peacefully`.
#[test]
fn end_playthrough_and_sandbox_death_settle_purse_and_guard_living() -> TestRes {
    let mut host = load_y200_host(false)?;
    let pid = host.db().ledger.player_id().expect("player id");
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        1_000.0,
        &MoneyCause::Custom("test".to_owned()),
    );
    // Attach a living beast owned by player.
    let bid = PersonId::from_u32(host.db_mut().alloc_id("people")).expect("bid");
    host.db_mut().upsert_person(
        bid,
        PersonRecord {
            id: bid.to_string(),
            name: "Test Beast".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some(pid.to_string()),
            active_in_combat: Some(true),
            ..PersonRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.beasts.push(Value::String(bid.to_string()));
    }

    // 1. Sandbox finalize refuses living host.
    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;
    let live_err = post_cmd(&mut host, Command::FinalizeSandboxDeath)?;
    assert!(
        matches!(live_err, Reply::Error { ref error } if error.code == "host_alive"),
        "expected host_alive, got {live_err:?}"
    );

    // 2. Kill player and test `retire_peacefully` refuses when `life_over == true`.
    let _ = host.db_mut().set_person_alive(pid, false);
    host.session_mut().life_over = true;
    let ret_err = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: true,
        },
    )?;
    assert!(
        matches!(ret_err, Reply::Error { ref error } if error.code == "life_already_over"),
        "expected life_already_over, got {ret_err:?}"
    );

    // 3. `EndPlaythrough { retire_peacefully: false }` settles purse + releases beasts.
    let end_ok = post_cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: false,
        },
    )?;
    assert!(matches!(end_ok, Reply::ActionAck { .. }), "end: {end_ok:?}");
    assert_eq!(count_dead_non_player_lt_nz(&host), 0);
    assert!(
        host.db()
            .people
            .get(bid)
            .is_some_and(|b| b.owner_id.is_none()),
        "beast must be released"
    );
    assert!(host.db().ledger_gap().abs() < 1e-5);

    // 4. Separate host: `FinalizeSandboxDeath` on dead sandbox player settles purse & resets `life_over = false`.
    let mut sb = load_y200_host(false)?;
    let spid = sb.db().ledger.player_id().expect("spid");
    let _ = sb.db_mut().ledger.mint(
        &Holder::Player,
        1_000.0,
        &MoneyCause::Custom("test".to_owned()),
    );
    let _ = post_cmd(&mut sb, Command::EnableSandboxMode)?;
    let _ = sb.db_mut().set_person_alive(spid, false);
    sb.session_mut().life_over = true;
    let fin = post_cmd(&mut sb, Command::FinalizeSandboxDeath)?;
    assert!(matches!(fin, Reply::ActionAck { .. }), "fin: {fin:?}");
    assert_eq!(count_dead_non_player_lt_nz(&sb), 0);
    assert!(!sb.session().life_over);
    assert_eq!(sb.session().playthrough_status, "observer");
    assert!(sb.db().ledger_gap().abs() < 1e-5);
    Ok(())
}

/// `RC5B-P1-01`: `S3_sects` real `war_deaths` are forwarded to `S10b_dynamic_ages` (not hardcoded `0`).
#[test]
fn ticker_forwards_real_s3_war_deaths_to_dynamic_ages() -> TestRes {
    let mut host = load_y200_host(true)?;
    // Find two active sects with members and open an active war so S3 resolves battles.
    let active_sects: Vec<SectId> = host
        .db()
        .sects
        .iter()
        .filter(|&(sid, s)| {
            s.status.as_deref() == Some("active") && host.db().by_sect(sid).len() >= 10
        })
        .map(|(sid, _)| sid)
        .take(4)
        .collect();
    assert!(active_sects.len() >= 2);
    let cur_year = host.year();
    let cur_season = host.season();
    for pair in active_sects.chunks(2) {
        if pair.len() == 2 {
            sim_world::sects::wars::open_war(
                host.db_mut(),
                &sim_world::sects::wars::WarRecord {
                    attacker: pair[0],
                    defender: pair[1],
                    goal: "hegemony".to_owned(),
                    target_region: None,
                    warscore: 0,
                    goal_threshold: 100,
                    started_year: cur_year,
                    started_season: cur_season,
                },
            );
        }
    }
    let mut saw_deaths_viol = false;
    let mut saw_accum = false;
    for _ in 0..8 {
        let _ = host.step_with_observer(true, "observer", None);
        if let Some(acc) = host
            .db()
            .world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get("annual_accum"))
            .and_then(Value::as_object)
        {
            saw_accum = true;
            if acc.get("deaths_viol").and_then(Value::as_u64).unwrap_or(0) > 0 {
                saw_deaths_viol = true;
                break;
            }
        }
    }
    assert!(
        saw_accum,
        "S10b_dynamic_ages world.w_world_ledgers['annual_accum'] missing"
    );
    assert!(
        saw_deaths_viol,
        "S3_sects war casualties must flow into S10b_dynamic_ages annual_accum.deaths_viol"
    );
    Ok(())
}

/// `RC5B-P1-04`: God Mode sect ops reject fallen sects, avoid truce split-brain, and clean all markets.
#[test]
fn god_mode_sect_ops_reject_fallen_sects_and_clean_all_markets() -> TestRes {
    let mut host = load_y200_host(true)?;
    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;

    let fallen = host
        .db()
        .sects
        .iter()
        .find(|(_, s)| s.status.as_deref() == Some("fallen"))
        .map(|(sid, _)| sid.to_string())
        .expect("fallen sect in y200");
    let active_pair: Vec<SectId> = host
        .db()
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref() == Some("active"))
        .map(|(sid, _)| sid)
        .take(3)
        .collect();
    assert!(active_pair.len() >= 3);
    let s_a = active_pair[0].to_string();
    let s_b = active_pair[1].to_string();

    // Fallen sect rejected by both `edit_sect_politics` and `edit_sect_treasury`.
    let pol_err = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "edit_sect_politics",
            target_id: Some(&fallen),
            secondary_id: Some(&s_a),
            text: Some("set_relation:war"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(
        matches!(pol_err, Reply::Error { ref error } if error.code == "sect_fallen"),
        "expected sect_fallen, got {pol_err:?}"
    );
    let tr_err = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "edit_sect_treasury",
            target_id: Some(&fallen),
            amount: Some(500.0),
            ..GodModeArgs::default()
        },
    )?;
    assert!(
        matches!(tr_err, Reply::Error { ref error } if error.code == "sect_fallen"),
        "expected sect_fallen, got {tr_err:?}"
    );

    // War -> divine peace clears active war cleanly (no split-brain).
    let _ = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "edit_sect_politics",
            target_id: Some(&s_a),
            secondary_id: Some(&s_b),
            text: Some("set_relation:war"),
            ..GodModeArgs::default()
        },
    )?;
    let peace_ok = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "edit_sect_politics",
            target_id: Some(&s_a),
            secondary_id: Some(&s_b),
            text: Some("set_relation:peace"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(peace_ok, Reply::ActionAck { .. }));
    let still_at_war = host
        .db()
        .world
        .w_wars
        .as_ref()
        .and_then(|w| w.get("wars")?.as_array())
        .is_some_and(|ws| {
            ws.iter().any(|w| {
                let a = w
                    .get("a")
                    .or_else(|| w.get("attacker"))
                    .and_then(Value::as_str);
                let d = w
                    .get("d")
                    .or_else(|| w.get("defender"))
                    .and_then(Value::as_str);
                (a == Some(s_a.as_str()) && d == Some(s_b.as_str()))
                    || (a == Some(s_b.as_str()) && d == Some(s_a.as_str()))
            })
        });
    assert!(!still_at_war, "divine peace left split-brain war in w_wars");

    // Shatter sect cleans non-`mk:{sid}` markets and preserves dead historical member's `former_sect_id`.
    let target_sid = active_pair[2];
    let ts_str = target_sid.to_string();
    let alt_mkey = format!("mk_custom_{ts_str}");
    let mut mfields = sim_core::OrdMap::new();
    mfields.insert("sect_id".to_owned(), Value::String(ts_str.clone()));
    host.db_mut().markets.insert(
        alt_mkey.clone(),
        MarketRecord {
            id: alt_mkey.clone(),
            fields: mfields,
        },
    );
    let dead_hist = PersonId::from_u32(host.db_mut().alloc_id("people")).expect("dead hist");
    host.db_mut().upsert_person(
        dead_hist,
        PersonRecord {
            id: dead_hist.to_string(),
            name: "Dead Elder".to_owned(),
            alive: false,
            former_sect_id: Some("s_old_orig".to_owned()),
            last_sect_id: Some("s_old_orig".to_owned()),
            ..PersonRecord::default()
        },
    );
    if let Some(s) = host.db_mut().sects.get_mut(target_sid) {
        s.members.push(dead_hist.to_string());
    }
    let sh_ok = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "shatter_sect",
            target_id: Some(&ts_str),
            ..GodModeArgs::default()
        },
    )?;
    assert!(
        matches!(sh_ok, Reply::ActionAck { .. }),
        "shatter: {sh_ok:?}"
    );
    assert!(
        !host.db().markets.contains_key(&alt_mkey),
        "non-mk:{{sid}} market must be removed"
    );
    assert_eq!(
        host.db()
            .people
            .get(dead_hist)
            .and_then(|p| p.former_sect_id.as_deref()),
        Some("s_old_orig"),
        "dead historical member must not be overwritten"
    );
    assert!(host.db().ledger_gap().abs() < 1e-5);
    Ok(())
}

/// `RC5B-P1-10`: Storyteller presets match `observer_mode.json`; custom dials clamp to bounds and switch preset to `"custom"`.
#[test]
fn storyteller_presets_and_clamps_match_observer_mode_json() -> TestRes {
    let mut host = load_y200_host(true)?;
    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;

    for (preset, exp_war, exp_crisis) in [
        ("peaceful_dao", 0.5, 0.5),
        ("turbulent_jianghu", 1.45, 1.45),
        ("cataclysmic_chaos", 2.0, 2.4),
    ] {
        let r = post_god_op(
            &mut host,
            &GodModeArgs {
                op: "set_storyteller_rules",
                text: Some(preset),
                ..GodModeArgs::default()
            },
        )?;
        assert!(
            matches!(r, Reply::ActionAck { .. }),
            "preset {preset}: {r:?}"
        );
        let rules = host.db().world.w_storyteller_rules.as_ref().expect("rules");
        let w = rules.get("war_mult").and_then(Value::as_f64).unwrap_or(0.0);
        let c = rules
            .get("crisis_freq_mult")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        assert!((w - exp_war).abs() < 1e-6, "{preset} war_mult={w}");
        assert!(
            (c - exp_crisis).abs() < 1e-6,
            "{preset} crisis_freq_mult={c}"
        );
    }

    // Custom dial clamps to `[0.5, 2.0]` for `war_mult` and switches preset to `"custom"`.
    let r = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "set_storyteller_rules",
            text: Some("dial:war_mult=9.5"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(matches!(r, Reply::ActionAck { .. }));
    let rules = host.db().world.w_storyteller_rules.as_ref().expect("rules");
    assert_eq!(
        rules.get("war_mult").and_then(Value::as_f64),
        Some(2.0),
        "war_mult must clamp to 2.0"
    );
    assert_eq!(
        rules.get("preset").and_then(Value::as_str),
        Some("custom"),
        "custom dial must switch preset to 'custom'"
    );
    Ok(())
}
