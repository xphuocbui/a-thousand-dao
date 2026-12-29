//! Tests for all 27 `god_mode_op`, all 10 Story Seeds, and Mutation Bug #11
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

fn load_plain_host() -> Result<SimHost, Box<dyn std::error::Error>> {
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
    Ok(host)
}

fn load_sandbox_host() -> Result<SimHost, Box<dyn std::error::Error>> {
    let mut host = load_plain_host()?;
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
            params: None,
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
fn all_27_god_mode_ops_and_mutation_bug_11_rollback_restore_exact_state()
-> Result<(), Box<dyn std::error::Error>> {
    assert_eq!(GOD_MODE_OPS.len(), 27);
    assert_eq!(story_seed_catalog().len(), 10);

    // Without a checkpoint, rollback must refuse cleanly.
    let mut fresh = load_sandbox_host()?;
    assert!(matches!(
        handle_rollback_divine_checkpoint(&mut fresh),
        Reply::Error { error } if error.code == "no_checkpoint"
    ));

    // Verify sandbox consent gate on a fresh non-sandbox host, and verify detaching an
    // already-latched sandbox host preserves the irreversible sandbox latch.
    let mut plain = load_plain_host()?;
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
    let mut latched = load_sandbox_host()?;
    let det_req = serde_json::to_vec(&WireRequest::Command {
        command: Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
        locale: Some("en".to_owned()),
    })?;
    let _: Reply = serde_json::from_slice(&latched.post(&det_req))?;
    assert_eq!(latched.session().playthrough_mode, "sandbox");

    // Exercise each of the 25 god_mode_op + Mutation Bug #11 rollback on a clean baseline.
    let mut host = load_sandbox_host()?;
    let base_hash = host.sim_hash();
    let base_people = host.world_summary().total_people;
    let base_items = host.world_summary().item_count;
    let base_sects = host.world_summary().sect_count;
    let base_events = host.world_summary().event_count;
    let base_player_bal = host.world_summary().player_balance;

    // Sample embodied player for trigger_event (y200_prestate.json embodies p5267).
    let embodied_player_id = host
        .db()
        .ledger
        .player_id()
        .ok_or("no embodied player in fixture")?
        .to_string();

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

    // Sample two distinct living unmarried non-beast adults with no blocking tie for `edit_tie`
    // `dao_lu` (`p1` is already married to `p1916` in `y200_prestate.json`).
    let unmarried_adults: Vec<sim_core::PersonId> = host
        .db()
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            let Some(p) = host.db().people.get(pid) else {
                return false;
            };
            !p.is_beast
                && p.age >= 18.0
                && p.spouse_id.as_deref().is_none_or(str::is_empty)
                && !matches!(
                    p.marital_status.as_deref(),
                    Some("married" | "vowed" | "vowed_widow" | "solitary")
                )
                && p.past_spouses.is_empty()
                && p.past_su_do.is_empty()
                && !p.extras.contains_key("past_ket_nghia")
                && p.extras
                    .get("mourning_until")
                    .or_else(|| p.extras.get("mourning_cd_until"))
                    .and_then(serde_json::Value::as_i64)
                    .unwrap_or(-1)
                    <= 0
                && !p.traits.iter().any(|t| {
                    matches!(
                        t.as_str(),
                        Some(
                            "vowed"
                                | "vowed_widow"
                                | "solitary"
                                | "celibate_strict"
                                | "celibate_elders"
                        )
                    )
                })
                && p.sect_id
                    .as_deref()
                    .and_then(|s| s.parse::<sim_core::SectId>().ok())
                    .and_then(|sid| host.db().sects.get(sid))
                    .is_none_or(|s| {
                        s.marriage_policy
                            .as_ref()
                            .and_then(serde_json::Value::as_str)
                            .unwrap_or("open")
                            .eq_ignore_ascii_case("open")
                    })
                && sim_world::ties::ties_ops::dao_lu_of(host.db(), pid).is_none()
        })
        .collect();
    let (tie_a_id, tie_b_id) = unmarried_adults
        .iter()
        .copied()
        .find_map(|a| {
            let pa = host.db().people.get(a)?;
            let a_s = a.to_string();
            unmarried_adults
                .iter()
                .copied()
                .find(|&b| {
                    let Some(pb) = host.db().people.get(b) else {
                        return false;
                    };
                    let b_s = b.to_string();
                    b != a
                        && pa.parent_id.as_deref() != Some(b_s.as_str())
                        && pa.co_parent_id.as_deref() != Some(b_s.as_str())
                        && pb.parent_id.as_deref() != Some(a_s.as_str())
                        && pb.co_parent_id.as_deref() != Some(a_s.as_str())
                        && !sim_world::ties::has_pin(host.db(), a, b, "su_do")
                        && !sim_world::ties::has_pin(host.db(), a, b, "ket_nghia")
                        && !sim_world::ties::has_pin(host.db(), a, b, "kin")
                })
                .map(|b| (a_s, b.to_string()))
        })
        .ok_or("no eligible unmarried pair for edit_tie dao_lu")?;

    let (gd_tech_id, gd_event_id, gd_trait_id): (String, String, String) = {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let gd = GameData::load(&FsAssetSource::new(dir, None))?;
        let tech = gd
            .items_cong_phap
            .templates
            .iter()
            .next()
            .map(|(_, k, _)| k.to_owned())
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
        let tr = gd
            .traits
            .iter()
            .next()
            .map(|(_, _, t)| t.id.clone())
            .unwrap_or_else(|| "brave".to_owned());
        (tech, ev, tr)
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
            op: "grant_dao_points",
            target_id: Some("p1"),
            amount: Some(5.0),
            ..GodModeArgs::default()
        },
        GodModeArgs {
            op: "grant_mastery_points",
            target_id: Some("p1"),
            amount: Some(2.0),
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
            // RC16-5B-11: `p1` is already Realm 3 in y200_prestate; advance to Realm 4 so it
            // applies a real mutation rather than a checkpoint-preserving same-realm no-op.
            amount: Some(4.0),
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
            target_id: Some(&embodied_player_id),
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
            target_id: Some(&tie_a_id),
            secondary_id: Some(&tie_b_id),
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
    assert_eq!(ops_cases.len(), 27);

    let s1_id = sim_core::SectId::from_u32(1).expect("s1");
    let base_s1_members: Vec<sim_core::PersonId> = host.db().by_sect(s1_id).to_vec();
    let base_p1_realm = host
        .db()
        .people
        .get(sim_core::PersonId::from_u32(1).expect("p1"))
        .map_or(0, |p| p.realm_index);
    let base_i1_owner = host
        .db()
        .items
        .get(sim_core::ItemId::from_u32(1).expect("i1"))
        .and_then(|it| it.owner_id.clone());

    for case in &ops_cases {
        // Use loaded catalog trait directly without cloning `SimHost` (`RC05-P0-03` / `RC05-P2-16`).
        let reply = if case.op == "edit_trait" {
            post_god_op(
                &mut host,
                &GodModeArgs {
                    text: Some(&gd_trait_id),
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
        if case.op == "advance_realm" {
            assert_eq!(
                host.db()
                    .people
                    .get(sim_core::PersonId::from_u32(1).expect("p1"))
                    .map(|p| p.realm_index),
                Some(4)
            );
        }
        if case.op == "transfer_artifact" {
            assert_eq!(
                host.db()
                    .items
                    .get(sim_core::ItemId::from_u32(1).expect("i1"))
                    .and_then(|it| it.owner_id.as_deref()),
                Some("p1000")
            );
            if let Some(ref old_s) = base_i1_owner
                && let Ok(old_pid) = old_s.parse::<sim_core::PersonId>()
                && let Some(op) = host.db().people.get(old_pid)
            {
                let still_eq = op.equipped.as_ref().is_some_and(|e| match e {
                    serde_json::Value::Array(a) => a.iter().any(|v| v.as_str() == Some("i1")),
                    serde_json::Value::Object(m) => m.values().any(|v| v.as_str() == Some("i1")),
                    _ => false,
                });
                assert!(
                    !still_eq,
                    "i1 must be unequipped from previous owner on transfer"
                );
            }
        }
        if case.op == "shatter_sect" {
            assert!(
                host.db().by_sect(s1_id).is_empty(),
                "shatter_sect must disperse all indexed s1 members"
            );
            for &mpid in &base_s1_members {
                if let Some(mp) = host.db().people.get(mpid) {
                    assert!(mp.sect_id.is_none());
                    assert_eq!(mp.last_sect_id.as_deref(), Some("s1"));
                }
            }
        }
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
        if case.op == "advance_realm" {
            assert_eq!(
                host.db()
                    .people
                    .get(sim_core::PersonId::from_u32(1).expect("p1"))
                    .map(|p| p.realm_index),
                Some(base_p1_realm)
            );
        }
        if case.op == "transfer_artifact" {
            assert_eq!(
                host.db()
                    .items
                    .get(sim_core::ItemId::from_u32(1).expect("i1"))
                    .and_then(|it| it.owner_id.clone()),
                base_i1_owner
            );
        }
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

#[test]
fn shatter_sect_cancels_auctions_and_guards_last_active_market()
-> Result<(), Box<dyn std::error::Error>> {
    let mut host = load_sandbox_host()?;
    let s1 = sim_core::SectId::from_u32(1).expect("s1");
    let s1_hq = host
        .db()
        .sects
        .get(s1)
        .and_then(|s| s.hq_place_id.clone())
        .ok_or("s1 missing hq_place_id")?;
    let s1_members: Vec<sim_core::PersonId> = host.db().by_sect(s1).to_vec();
    let auc_id = sim_core::AuctionId::from_u32(999).ok_or("bad auction id")?;
    let auc_key = auc_id.to_string();
    let (yr, sn) = (i64::from(host.year()), i64::from(host.season()));
    host.db_mut().upsert_auction(
        auc_id,
        sim_data::AuctionRecord {
            id: auc_key,
            year: yr,
            season: sn,
            status: "open".to_owned(),
            place_id: s1_hq,
            market_sect_id: "s1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            ..sim_data::AuctionRecord::default()
        },
    );
    let reply = post_god_op(
        &mut host,
        &GodModeArgs {
            op: "shatter_sect",
            target_id: Some("s1"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(
        matches!(reply, Reply::ActionAck { .. }),
        "expected shatter_sect ok, got {reply:?}"
    );
    let auc_status = host
        .db()
        .auctions
        .get(auc_id)
        .map(|a| a.status.as_str())
        .unwrap_or("removed");
    assert!(
        !matches!(auc_status, "open" | "announced" | "scheduled"),
        "open auction at s1 HQ must be cancelled before treasury burn, got '{auc_status}'"
    );
    assert!(host.db().by_sect(s1).is_empty());
    for mpid in s1_members {
        if let Some(mp) = host.db().people.get(mpid) {
            assert!(mp.sect_id.is_none());
            assert_eq!(mp.last_sect_id.as_deref(), Some("s1"));
        }
    }
    assert!(host.db().ledger.balance(&sim_state::Holder::Sect(s1)).abs() < 1e-9);
    assert!(host.db().ledger_gap().abs() < 1e-5);
    host.db().audit().expect("audit clean after shatter");

    // Guard: refuse shattering the continent's last remaining active market sect (`RC505-P0-19`).
    let mut only_mkt = load_sandbox_host()?;
    let drop_keys: Vec<String> = only_mkt
        .db()
        .markets
        .keys()
        .filter(|k| k.as_str() != "mk:s1")
        .cloned()
        .collect();
    for k in drop_keys {
        only_mkt.db_mut().markets.shift_remove(&k);
    }
    let pre_hash = only_mkt.sim_hash();
    let refused = post_god_op(
        &mut only_mkt,
        &GodModeArgs {
            op: "shatter_sect",
            target_id: Some("s1"),
            ..GodModeArgs::default()
        },
    )?;
    assert!(
        matches!(refused, Reply::Error { ref error } if error.code == "last_active_market"),
        "expected last_active_market refusal, got {refused:?}"
    );
    assert_eq!(only_mkt.sim_hash(), pre_hash);
    Ok(())
}
