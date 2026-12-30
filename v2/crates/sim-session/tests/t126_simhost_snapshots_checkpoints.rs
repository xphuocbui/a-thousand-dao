//! Wave 6A `T-126` regression suite:
//! 1. Unified `SimHost::encode_ttd2_snapshot` parity between `Command::SaveSnapshot` and
//!    `Command::SaveToSlot` (`pending_event {}` normalization, `__divine_*` hygiene, persisted
//!    host-field sync, and strict `sim_hash()` invariance across both commands).
//! 2. Host-owned `memory_slots` and 3-slot `divine_checkpoints` ring with zero global `Mutex`
//!    leakage across concurrent / parallel / cloned `SimHost` instances, clean rollback (including
//!    failed audit/hash restoration preserving the slot and dirty host hash), and `reset_transient_host_state`
//!    preservation of `memory_slots` while clearing `divine_checkpoints`.
//! 3. Clean deprecation of `Command::LoadFromSlot` preserving wire compatibility.

use std::io::Read;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};
use std::thread;

use serde_json::{Value, json};
use sim_api::{Command, Reply, U64Str, ViewReq, WireRequest};
use sim_data::{FsAssetSource, GameData};
use sim_session::god_mode::{
    checkpoint_cooldown_remaining, has_divine_checkpoint, list_divine_checkpoints,
};
use sim_session::lifecycle::list_memory_slots_for_host;
use sim_session::{SimHost, decode_base64, decode_world_ttd2};
use sim_state::import_godot_json_save;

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

fn load_y200_host(seed: u64) -> TestRes<SimHost> {
    let y200_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&y200_path)?;
    let mut text = String::new();
    file.read_to_string(&mut text)?;
    let save = import_godot_json_save(text.as_bytes())?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(shared_gd()?);
    let year = i32::try_from(save.session.year).unwrap_or(0);
    let season = u32::try_from(save.session.season.max(0)).unwrap_or(0);
    let rng_state = save.session.rng_state.parse::<u64>().unwrap_or(seed);
    host.install_world_state(year, season, seed, rng_state, save.db, false);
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

#[test]
fn t126_save_snapshot_and_save_to_slot_share_unified_ttd2_normalization_and_hash_invariance()
-> TestRes {
    let mut host = load_y200_host(126_001)?;
    assert!(matches!(
        post_cmd(&mut host, Command::EnableSandboxMode)?,
        Reply::ActionAck { .. }
    ));
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::SaveDivineCheckpoint {
                label: Some("Pre-Save".to_owned()),
            }
        )?,
        Reply::ActionAck { .. }
    ));
    assert!(has_divine_checkpoint(&host));

    // Set `pending_event = Value::Null` (absent event) so we verify BOTH SaveSnapshot and SaveToSlot
    // normalize it to `{}` inside the TTD2 archive while restoring exact live `Value::Null` and `sim_hash()`.
    host.session_mut().pending_event = Value::Null;
    let hash_before = host.sim_hash();

    let (snap_b64, snap_raw_len) = match post_cmd(&mut host, Command::SaveSnapshot)? {
        Reply::SaveSnapshot {
            ttd2_base64,
            raw_len,
        } => (ttd2_base64, raw_len),
        other => panic!("expected SaveSnapshot, got {other:?}"),
    };
    assert!(snap_raw_len > 0);
    assert_eq!(host.session().pending_event, Value::Null);
    assert_eq!(
        host.sim_hash(),
        hash_before,
        "SaveSnapshot must leave sim_hash() strictly invariant"
    );
    assert!(
        has_divine_checkpoint(&host),
        "SaveSnapshot must preserve live divine checkpoint"
    );

    let matching_label = format!("Year {} Season {}", host.year(), host.season());
    let (slot_b64, slot_raw_len) = match post_cmd(
        &mut host,
        Command::SaveToSlot {
            slot_id: "slot_unified".to_owned(),
            label: matching_label,
        },
    )? {
        Reply::SaveSnapshot {
            ttd2_base64,
            raw_len,
        } => (ttd2_base64, raw_len),
        other => panic!("expected SaveSnapshot from SaveToSlot, got {other:?}"),
    };
    assert_eq!(host.session().pending_event, Value::Null);
    assert_eq!(
        host.sim_hash(),
        hash_before,
        "SaveToSlot must leave sim_hash() strictly invariant"
    );
    assert_eq!(
        snap_raw_len, slot_raw_len,
        "SaveSnapshot and SaveToSlot with identical label must produce identical raw_len"
    );

    let snap_bytes = decode_base64(&snap_b64)?;
    let slot_bytes = decode_base64(&slot_b64)?;
    assert_eq!(
        snap_bytes, slot_bytes,
        "SaveSnapshot and SaveToSlot with identical label must emit byte-identical TTD2 archives"
    );

    let (_meta, decoded) = decode_world_ttd2(&snap_bytes)?;
    assert_eq!(
        decoded.session.pending_event,
        json!({}),
        "SaveSnapshot must normalize absent pending_event to v1 {{}} shape"
    );
    assert!(
        !decoded
            .session
            .heir_baselines
            .contains_key("__divine_checkpoint_id"),
        "TTD2 must strip __divine_checkpoint_id"
    );
    assert!(
        !decoded
            .session
            .heir_baselines
            .contains_key("__divine_last_op_summary"),
        "TTD2 must strip __divine_last_op_summary"
    );
    Ok(())
}

#[test]
fn t126_concurrent_and_cloned_hosts_isolate_memory_slots_and_divine_checkpoints() -> TestRes {
    let mut base = load_y200_host(126_002)?;
    assert!(matches!(
        post_cmd(&mut base, Command::EnableSandboxMode)?,
        Reply::ActionAck { .. }
    ));
    assert!(matches!(
        post_cmd(
            &mut base,
            Command::SaveToSlot {
                slot_id: "base_slot".to_owned(),
                label: "Base Only".to_owned(),
            }
        )?,
        Reply::SaveSnapshot { .. }
    ));
    assert!(matches!(
        post_cmd(
            &mut base,
            Command::SaveDivineCheckpoint {
                label: Some("Base CP".to_owned()),
            }
        )?,
        Reply::ActionAck { .. }
    ));
    assert_eq!(list_memory_slots_for_host(&base).len(), 1);
    assert_eq!(list_divine_checkpoints(&base).len(), 1);

    // Cloned SimHost must NOT inherit parent's memory_slots or divine_checkpoints.
    let cloned = base.clone();
    assert!(
        list_memory_slots_for_host(&cloned).is_empty(),
        "cloned host must start with empty memory_slots"
    );
    assert!(
        list_divine_checkpoints(&cloned).is_empty(),
        "cloned host must start with empty divine_checkpoints"
    );
    assert!(!has_divine_checkpoint(&cloned));

    // Dropping the clone must never touch parent's slots or checkpoints.
    drop(cloned);
    assert_eq!(list_memory_slots_for_host(&base).len(), 1);
    assert_eq!(list_divine_checkpoints(&base).len(), 1);

    // Parallel threads running same-seed SimHost instances stay 100% isolated without global Mutexes.
    let gd = shared_gd()?;
    thread::scope(|scope| -> Result<(), String> {
        let handles: Vec<_> = (0..4_u32)
            .map(|idx| {
                let gd = Arc::clone(&gd);
                scope.spawn(move || -> Result<(), String> {
                    let mut h = SimHost::new(999_126);
                    h.attach_game_data(gd);
                    let _ =
                        post_cmd(&mut h, Command::EnableSandboxMode).map_err(|e| e.to_string())?;
                    let slot_name = format!("thread_slot_{idx}");
                    let _ = post_cmd(
                        &mut h,
                        Command::SaveToSlot {
                            slot_id: slot_name.clone(),
                            label: format!("Thread {idx}"),
                        },
                    )
                    .map_err(|e| e.to_string())?;
                    for cp_i in 1..=4_u32 {
                        let _ = post_cmd(
                            &mut h,
                            Command::SaveDivineCheckpoint {
                                label: Some(format!("T{idx}-CP{cp_i}")),
                            },
                        )
                        .map_err(|e| e.to_string())?;
                    }
                    let slots = list_memory_slots_for_host(&h);
                    if slots.len() != 1 || slots[0].slot_id != slot_name {
                        return Err(format!("thread {idx} saw unexpected slots: {slots:?}"));
                    }
                    let cps = list_divine_checkpoints(&h);
                    if cps.len() != 3 || cps[0].decree_label != format!("T{idx}-CP4") {
                        return Err(format!("thread {idx} saw unexpected checkpoints: {cps:?}"));
                    }
                    let _ = post_cmd(
                        &mut h,
                        Command::RollbackDivineCheckpointSlot { slot: cps[0].slot },
                    )
                    .map_err(|e| e.to_string())?;
                    if list_divine_checkpoints(&h).len() != 2 {
                        return Err(format!(
                            "thread {idx} expected 2 checkpoints after rollback"
                        ));
                    }
                    Ok(())
                })
            })
            .collect();

        for handle in handles {
            handle
                .join()
                .map_err(|_| "parallel SimHost worker panicked")??;
        }
        Ok(())
    })?;

    // Reloading a TTD2 save clears transient divine_checkpoints while keeping host memory_slots (`RC16-5A-25`).
    let snap_b64 = match post_cmd(&mut base, Command::SaveSnapshot)? {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => panic!("expected SaveSnapshot, got {other:?}"),
    };
    assert!(matches!(
        post_cmd(
            &mut base,
            Command::LoadTtd2 {
                base64_bytes: snap_b64,
            }
        )?,
        Reply::WorldSummary(_)
    ));
    assert!(
        list_divine_checkpoints(&base).is_empty(),
        "LoadTtd2 must clear transient divine_checkpoints"
    );
    assert_eq!(checkpoint_cooldown_remaining(&base), 0);
    assert_eq!(
        list_memory_slots_for_host(&base).len(),
        1,
        "LoadTtd2 must preserve per-host memory_slots (RC16-5A-25)"
    );
    Ok(())
}

#[test]
fn t126_deprecated_load_from_slot_preserves_wire_compatibility_and_god_mode_view() -> TestRes {
    let mut host = SimHost::new(126_003);

    // Wire JSON payload for `load_from_slot` still deserializes and returns expected error codes.
    let raw_wire = br#"{"kind":"command","command":{"kind":"load_from_slot","slot_id":"slot_1"},"locale":"en"}"#;
    let reply: Reply = serde_json::from_slice(&host.post(raw_wire))?;
    match reply {
        Reply::Error { error } => {
            assert_eq!(error.code, "host_storage_required");
            assert!(
                error.message.to_ascii_lowercase().contains("deprecated"),
                "expected deprecation notice in error message, got: {}",
                error.message
            );
            assert!(error.message.contains("load_ttd2"));
        }
        other => panic!("expected host_storage_required error, got {other:?}"),
    }

    let empty_wire =
        br#"{"kind":"command","command":{"kind":"load_from_slot","slot_id":"   "},"locale":"en"}"#;
    let empty_reply: Reply = serde_json::from_slice(&host.post(empty_wire))?;
    assert!(matches!(
        empty_reply,
        Reply::Error { error } if error.code == "invalid_slot"
    ));

    // Verify GodModeState view reads directly from host-owned divine_checkpoints ring.
    assert!(matches!(
        post_cmd(&mut host, Command::EnableSandboxMode)?,
        Reply::ActionAck { .. }
    ));
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::SaveDivineCheckpoint {
                label: Some("View Check".to_owned()),
            }
        )?,
        Reply::ActionAck { .. }
    ));
    match post_view(&mut host, ViewReq::GodModeState)? {
        Reply::GodModeState(gm) => {
            assert!(gm.has_divine_checkpoint);
            assert_eq!(gm.checkpoints.as_ref().map(Vec::len), Some(1));
            assert_eq!(gm.checkpoint_decree.as_deref(), Some("View Check"));
            assert_eq!(gm.checkpoint_cooldown_seasons, Some(4));
        }
        other => panic!("expected GodModeState, got {other:?}"),
    }

    // SaveSlots view reads directly from host-owned memory_slots map.
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::SaveToSlot {
                slot_id: "slot_a".to_owned(),
                label: "Alpha".to_owned(),
            }
        )?,
        Reply::SaveSnapshot { .. }
    ));
    match post_view(&mut host, ViewReq::SaveSlots)? {
        Reply::SaveSlots(s) => {
            assert_eq!(s.active_seed, U64Str::from_u64(126_003));
            assert_eq!(s.slots.len(), 1);
            assert_eq!(s.slots[0].slot_id, "slot_a");
        }
        other => panic!("expected SaveSlots, got {other:?}"),
    }
    Ok(())
}
