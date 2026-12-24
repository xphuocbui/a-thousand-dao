//! Tests for all 25 `god_mode_op`, all 10 Story Seeds, and Mutation Bug #11
//! `RollbackDivineCheckpoint` (exact `sim_hash`, `MoneyLedger`, and cleared cache restoration).

use std::io::Read;
use std::path::PathBuf;
use std::sync::Arc;

use sim_api::{Command, Reply, ViewReq, WireRequest};
use sim_data::{FsAssetSource, GameData};
use sim_session::SimHost;
use sim_session::god_mode::{
    GOD_MODE_OPS, GodModeArgs, handle_rollback_divine_checkpoint, story_seed_catalog,
};
use sim_state::import_godot_json_save;

fn load_sandbox_host() -> Result<SimHost, Box<dyn std::error::Error>> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = Arc::new(GameData::load(&FsAssetSource::new(dir, None))?);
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
    host.install_world_state(year, season, 2026, rng_state, save.db, true);
    let req = serde_json::to_vec(&WireRequest::Command {
        command: Command::EnableSandboxMode,
        locale: Some("en".to_owned()),
    })?;
    let _: Reply = serde_json::from_slice(&host.post(&req))?;
    Ok(host)
}

fn post_cmd(host: &mut SimHost, command: Command) -> Result<Reply, Box<dyn std::error::Error>> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn post_god_op(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<Reply, Box<dyn std::error::Error>> {
    post_cmd(
        host,
        Command::GodModeOp {
            op: args.op.to_owned(),
            target_id: args.target_id.map(str::to_owned),
            secondary_id: args.secondary_id.map(str::to_owned),
            amount: args.amount,
            text: args.text.map(str::to_owned),
            flag: args.flag,
        },
    )
}

fn post_view(host: &mut SimHost, view: ViewReq) -> Result<Reply, Box<dyn std::error::Error>> {
    let req = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

#[test]
fn all_25_god_mode_ops_and_mutation_bug_11_rollback_restore_exact_state()
-> Result<(), Box<dyn std::error::Error>> {
    assert_eq!(GOD_MODE_OPS.len(), 25);
    assert_eq!(story_seed_catalog().len(), 10);

    // Without a checkpoint, rollback must refuse cleanly.
    let mut fresh = load_sandbox_host()?;
    assert!(matches!(
        handle_rollback_divine_checkpoint(&mut fresh),
        Reply::Error { error } if error.code == "no_checkpoint"
    ));

    // Verify sandbox consent gate on non-sandbox session.
    let mut plain = load_sandbox_host()?;
    let det_req = serde_json::to_vec(&WireRequest::Command {
        command: Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
        locale: Some("en".to_owned()),
    })?;
    let _: Reply = serde_json::from_slice(&plain.post(&det_req))?;
    assert!(matches!(
        post_god_op(
            &mut plain,
            &GodModeArgs {
                op: "grant_stones",
                target_id: Some("p1"),
                amount: Some(100.0),
                ..GodModeArgs::default()
            },
        )?,
        Reply::Error { error } if error.code == "needs_sandbox_consent"
    ));

    // Exercise each of the 25 god_mode_op + Mutation Bug #11 rollback on a clean baseline.
    let mut host = load_sandbox_host()?;
    let base_hash = host.sim_hash();
    let base_people = host.world_summary().total_people;
    let base_items = host.world_summary().item_count;
    let base_sects = host.world_summary().sect_count;
    let base_events = host.world_summary().event_count;
    let base_player_bal = host.world_summary().player_balance;

    // Sample non-leader NPC for found_sect success test.
    let founder_id = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&pid| {
            let ps = pid.to_string();
            host.db().people.get(pid).is_some_and(|p| !p.is_beast)
                && !host
                    .db()
                    .sects
                    .iter()
                    .any(|(_, s)| s.leader_id.as_deref() == Some(ps.as_str()))
        })
        .ok_or("no eligible founder NPC")?
        .to_string();

    let (gd_tech_id, gd_event_id): (String, String) = {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let gd = GameData::load(&FsAssetSource::new(dir, None))?;
        let tech = gd
            .items_cong_phap
            .templates
            .iter()
            .next()
            .map(|(_, k, _)| k.to_owned())
            .or_else(|| gd.combat_arts.iter().next().map(|(_, k, _)| k.to_owned()))
            .unwrap_or_else(|| "basic_qi".to_owned());
        let ev = gd
            .story_events
            .iter()
            .next()
            .map(|(_, k, _)| k.to_owned())
            .or_else(|| {
                gd.events_templates
                    .templates
                    .iter()
                    .next()
                    .map(|(_, k, _)| k.to_owned())
            })
            .unwrap_or_else(|| "divine_omen".to_owned());
        (tech, ev)
    };

    let ops_cases: Vec<GodModeArgs<'_>> = vec![
        GodModeArgs {
            op: "grant_stones",
            target_id: Some("p1"),
            amount: Some(500.0),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "drain_stones",
            target_id: Some("p1"),
            amount: Some(10.0),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "spawn_item",
            target_id: Some("p1"),
            amount: Some(1.0),
            text: Some("ngung_khi_thao"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "transfer_artifact",
            target_id: Some("p1000"),
            secondary_id: Some("i1"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "advance_realm",
            target_id: Some("p1"),
            amount: Some(3.0),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "grant_technique",
            target_id: Some("p1"),
            text: Some(&gd_tech_id),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "restore_vitality",
            target_id: Some("p1"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "adjust_lifespan",
            target_id: Some("p1"),
            amount: Some(25.0),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "edit_trait",
            target_id: Some("p1000"),
            text: Some("brave"),
            flag: Some(true),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "trigger_tribulation",
            target_id: Some("p1"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "trigger_event",
            target_id: Some("p1"),
            text: Some(&gd_event_id),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "trigger_arc",
            target_id: Some("p1"),
            text: Some("relic_scramble"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "edit_tie",
            target_id: Some("p1"),
            secondary_id: Some("p1000"),
            text: Some("dao_lu"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "relocate_npc",
            target_id: Some("p1"),
            secondary_id: Some("l1"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "force_duel",
            target_id: Some("p1"),
            secondary_id: Some("p1000"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "trigger_world_cycle",
            text: Some("secret_realm"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "shift_land_qi",
            target_id: Some("l1"),
            amount: Some(1.5),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "edit_sect_politics",
            target_id: Some("s1"),
            secondary_id: Some("s10"),
            text: Some("set_relation:war"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "edit_sect_treasury",
            target_id: Some("s1"),
            amount: Some(1_000.0),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "set_storyteller_rules",
            text: Some("turbulent_jianghu"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "create_cultivator",
            secondary_id: Some("l1"),
            text: Some("HeavenBorn"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "drop_relic_lure",
            target_id: Some("l1"),
            text: Some("SkySeal"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "found_sect",
            target_id: Some(&founder_id),
            secondary_id: Some("l1"),
            text: Some("NewDawnSect"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "shatter_sect",
            target_id: Some("s1"),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "bless_bloodline",
            target_id: Some("p1"),
            text: Some("SolarLine"),
            ..GodModeArgs::default()
        },
    ];
    assert_eq!(ops_cases.len(), 25);

    for case in &ops_cases {
        // Pick a valid trait dynamically if "brave" isn't in catalog.
        let owned_trait: String;
        let reply = if case.op == "edit_trait" {
            let mut tmp = host.clone();
            let first_trait = post_view(&mut tmp, ViewReq::CodexState)
                .ok()
                .and_then(|r| match r {
                    Reply::CodexState(c) => c
                        .entries
                        .into_iter()
                        .find(|e| e.book == "traits")
                        .map(|e| e.entry_id.trim_start_matches("trait:").to_owned()),
                    _ => None,
                })
                .unwrap_or_else(|| "brave".to_owned());
            owned_trait = first_trait;
            post_god_op(
                &mut host,
                &GodModeArgs {
                    text: Some(&owned_trait),
                    ..case.clone()
                },
            )?
        } else {
            post_god_op(&mut host, case)?
        };
        assert!(
            matches!(reply, Reply::ActionAck { .. }),
            "god op '{}' failed: {reply:?}",
            case.op
        );
        assert!(host.db().ledger_gap().abs() < 1e-5);
        host.db().audit().expect("audit clean after god op");

        // Verify GodModeState exposes has_divine_checkpoint == true before rollback.
        match post_view(&mut host, ViewReq::GodModeState)? {
            Reply::GodModeState(gm) => {
                assert!(
                    gm.has_divine_checkpoint,
                    "checkpoint flag missing after {}",
                    case.op
                );
                assert!(gm.last_op_summary.is_some());
            }
            other => panic!("expected GodModeState, got {other:?}"),
        }

        // Rollback MUST restore exact pre-intervention hash, counts, ledger, and purge caches!
        let rb = handle_rollback_divine_checkpoint(&mut host);
        assert!(
            matches!(rb, Reply::ActionAck { ref action, .. } if action == "rollback_divine_checkpoint"),
            "rollback failed after {}: {rb:?}",
            case.op
        );
        assert_eq!(
            host.sim_hash(),
            base_hash,
            "sim_hash mismatch after rollback of {}",
            case.op
        );
        let summary = host.world_summary();
        assert_eq!(
            summary.total_people, base_people,
            "people count drift on {}",
            case.op
        );
        assert_eq!(
            summary.item_count, base_items,
            "item count drift on {}",
            case.op
        );
        assert_eq!(
            summary.sect_count, base_sects,
            "sect count drift on {}",
            case.op
        );
        assert_eq!(
            summary.event_count, base_events,
            "event count drift on {}",
            case.op
        );
        assert!(
            (summary.player_balance - base_player_bal).abs() < 1e-9,
            "player balance drift on {}",
            case.op
        );
        assert!(summary.money_ledger_gap.abs() < 1e-5);
        host.db().audit().expect("audit clean after rollback");
    }

    Ok(())
}

#[test]
fn all_10_story_seeds_execute_and_rollback_atomically() -> Result<(), Box<dyn std::error::Error>> {
    let mut host = load_sandbox_host()?;
    let base_hash = host.sim_hash();
    let seeds = story_seed_catalog();
    assert_eq!(seeds.len(), 10);

    for seed in &seeds {
        let reply = post_cmd(
            &mut host,
            Command::RunStorySeed {
                seed_id: seed.seed_id.clone(),
                target_id: None,
            },
        )?;
        assert!(
            matches!(reply, Reply::ActionAck { .. }),
            "story seed '{}' failed: {reply:?}",
            seed.seed_id
        );
        assert_ne!(
            host.sim_hash(),
            base_hash,
            "seed '{}' should mutate world",
            seed.seed_id
        );
        assert!(host.db().ledger_gap().abs() < 1e-5);
        host.db().audit().expect("audit clean after story seed");

        let rb = handle_rollback_divine_checkpoint(&mut host);
        assert!(matches!(rb, Reply::ActionAck { .. }));
        assert_eq!(
            host.sim_hash(),
            base_hash,
            "seed '{}' rollback hash mismatch",
            seed.seed_id
        );
        assert!(host.db().ledger_gap().abs() < 1e-5);
        host.db().audit().expect("audit clean after seed rollback");
    }
    Ok(())
}
