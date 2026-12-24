//! Playthrough lifecycle, NewGame, in-memory save-slot metadata, possession, and sandbox handlers.
//!
//! Strictly zero filesystem I/O: `SaveToSlot` records metadata in memory and emits `TTD2` base64
//! bytes for desktop FS / Web OPFS persistence; `LoadFromSlot` delegates host byte retrieval to
//! `Command::LoadTtd2` (never touches disk).

use std::collections::BTreeMap;
use std::sync::{Mutex, OnceLock};

use sim_api::{AudioCue, Reply, SaveSlotDto, U64Str, WireError};
use sim_core::PersonId;

use crate::SimHost;
use crate::save::{SaveMeta, encode_base64};
use crate::save_world::{WorldSaveInput, encode_world_ttd2};
use crate::worldgen::{WorldGenOptions, generate_world};

fn slot_registry() -> &'static Mutex<BTreeMap<(u64, String), SaveSlotDto>> {
    static REG: OnceLock<Mutex<BTreeMap<(u64, String), SaveSlotDto>>> = OnceLock::new();
    REG.get_or_init(|| Mutex::new(BTreeMap::new()))
}

/// Returns recorded in-memory save slot metadata for `seed` (empty if none saved yet).
#[must_use]
pub fn list_memory_slots(seed: u64) -> Vec<SaveSlotDto> {
    slot_registry()
        .lock()
        .map(|reg| {
            reg.iter()
                .filter(|((s, _), _)| *s == seed)
                .map(|(_, dto)| dto.clone())
                .collect()
        })
        .unwrap_or_default()
}

/// Handles `Command::NewGame` through the [`crate::worldgen::generate_world`] seam.
pub fn handle_new_game(
    host: &mut SimHost,
    seed: &U64Str,
    name: String,
    origin_id: String,
    root_id: String,
    observer_start: bool,
    storyteller_preset: String,
) -> Reply {
    let Some(gd) = host.game_data.clone() else {
        return err(
            "game_data_not_loaded",
            "NewGame requires loaded GameData definitions",
        );
    };
    let parsed_seed = match seed.to_u64() {
        Ok(s) => s,
        Err(e) => return err("invalid_seed", format!("Invalid seed '{}': {e}", seed.0)),
    };
    let opts = WorldGenOptions {
        player_name: name,
        origin_id,
        root_id,
        observer_start,
        storyteller_preset: storyteller_preset.clone(),
    };
    match generate_world(&gd, parsed_seed, &opts) {
        Ok((session, db)) => {
            let year = i32::try_from(session.year).unwrap_or(0);
            let season = u32::try_from(session.season.max(0)).unwrap_or(0);
            let rng_state = session.rng_state.parse::<u64>().unwrap_or(parsed_seed);
            host.storyteller_preset = storyteller_preset;
            host.install_world_state(year, season, parsed_seed, rng_state, db, observer_start);
            host.session = session;
            Reply::WorldSummary(host.world_summary())
        }
        Err(e) => err("worldgen_failed", e.to_string()),
    }
}

/// Emits a `TTD2` save archive for host-side atomic persistence (Desktop FS / Web OPFS)
/// and updates in-memory slot metadata for [`ViewReq::SaveSlots`].
pub fn handle_save_to_slot(host: &mut SimHost, slot_id: &str, label: &str) -> Reply {
    let clean_slot = slot_id.trim();
    if clean_slot.is_empty() {
        return err("invalid_slot", "slot_id cannot be empty");
    }
    let display_label = if label.trim().is_empty() {
        format!("{clean_slot}: Y{} S{}", host.year, host.season)
    } else {
        label.trim().to_owned()
    };
    let meta = SaveMeta {
        schema_version: 1,
        season: host.season,
        seed: host.seed.to_string(),
        label: display_label.clone(),
    };
    let input = WorldSaveInput {
        year: host.year,
        season: host.season,
        seed: host.seed,
        rng_state: host.rng.state(),
        frontend: &host.frontend,
        session: &host.session,
        db: &host.db,
    };
    match encode_world_ttd2(&meta, &input) {
        Ok(archive) => {
            let raw_len = if archive.len() >= 14 {
                u32::from_le_bytes([archive[10], archive[11], archive[12], archive[13]])
            } else {
                0
            };
            if let Ok(mut reg) = slot_registry().lock() {
                reg.insert(
                    (host.seed, clean_slot.to_owned()),
                    SaveSlotDto {
                        slot_id: clean_slot.to_owned(),
                        label: display_label,
                        year: host.year,
                        season: host.season,
                        seed: U64Str::from_u64(host.seed),
                        byte_len: u32::try_from(archive.len()).unwrap_or(u32::MAX),
                        schema_version: 1,
                        is_autosave: clean_slot.starts_with("autosave"),
                    },
                );
            }
            Reply::SaveSnapshot {
                ttd2_base64: encode_base64(&archive),
                raw_len,
            }
        }
        Err(e) => err("save_failed", e.to_string()),
    }
}

/// Acknowledges slot load delegation (host reads disk/OPFS bytes and dispatches `LoadTtd2`).
pub fn handle_load_from_slot(slot_id: &str) -> Reply {
    if slot_id.trim().is_empty() {
        return err("invalid_slot", "slot_id cannot be empty");
    }
    err(
        "host_storage_required",
        format!("Host must read TTD2 bytes for slot '{slot_id}' and dispatch load_ttd2"),
    )
}

/// Deletes in-memory slot metadata and acknowledges host-side deletion (sim never touches disk).
pub fn handle_delete_save_slot(host: &SimHost, slot_id: &str) -> Reply {
    let clean_slot = slot_id.trim();
    if clean_slot.is_empty() {
        return err("invalid_slot", "slot_id cannot be empty");
    }
    if let Ok(mut reg) = slot_registry().lock() {
        reg.remove(&(host.seed, clean_slot.to_owned()));
    }
    ack(
        "delete_save_slot",
        format!("Host deletion requested for slot '{clean_slot}'"),
        host.sim_hash(),
    )
}

/// Switches playthrough conclusion state (`retire_peacefully` checks pinnacle realm;
/// standard ending requires `life_over`).
pub fn handle_end_playthrough(host: &mut SimHost, retire_peacefully: bool) -> Reply {
    if retire_peacefully {
        let realm = host
            .session
            .player_id
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| host.db.people.get(pid))
            .map_or(0, |p| p.realm_index);
        if realm < 4 {
            return err("not_at_pinnacle", "not_at_pinnacle");
        }
    } else if !host.session.life_over {
        return err("no_succession_waiting", "No succession is waiting to end.");
    }
    host.observer_mode = true;
    host.session.playthrough_mode = "observer".to_owned();
    host.recompute_sim_hash();
    let msg = if retire_peacefully {
        "Retired peacefully; detached to observer mode."
    } else {
        "Playthrough ended; detached to observer mode."
    };
    ack("end_playthrough", msg.to_owned(), host.sim_hash())
}

/// Transfers active player control and ledger `Holder::Player` to a living NPC.
pub fn handle_possess_npc(host: &mut SimHost, person_id: &str) -> Reply {
    let Ok(target) = person_id.trim().parse::<PersonId>() else {
        return err("invalid_person", format!("Invalid person ID '{person_id}'"));
    };
    let Some(is_alive) = host.db.people.get(target).map(|p| p.alive) else {
        return err("not_found", format!("Person '{person_id}' not found"));
    };
    if !is_alive {
        return err(
            "dead_person",
            format!("Cannot possess deceased person '{person_id}'"),
        );
    }
    let prev = host.db.ledger.player_id();
    if let Some(old_pid) = prev
        && let Some(old) = host.db.people.get_mut(old_pid)
    {
        old.is_player = false;
    }
    host.db.ledger.migrate_player(prev, Some(target));
    if let Some(next_p) = host.db.people.get_mut(target) {
        next_p.is_player = true;
    }
    host.session.player_id = target.to_string();
    host.observer_mode = false;
    host.session.playthrough_mode = "mortal".to_owned();
    host.recompute_sim_hash();
    ack(
        "possess_npc",
        format!("Possessed {person_id}"),
        host.sim_hash(),
    )
}

/// Enables creative sandbox mode on the active session.
pub fn handle_enable_sandbox_mode(host: &mut SimHost) -> Reply {
    host.session.playthrough_mode = "sandbox".to_owned();
    host.recompute_sim_hash();
    ack(
        "enable_sandbox_mode",
        "Sandbox mode enabled".to_owned(),
        host.sim_hash(),
    )
}

/// Finalizes sandbox death state transition (refuses when sandbox mode is not active).
pub fn handle_finalize_sandbox_death(host: &mut SimHost) -> Reply {
    if host.session.playthrough_mode != "sandbox" {
        return err("not_sandbox", "not_sandbox");
    }
    host.observer_mode = true;
    host.session.life_over = true;
    host.recompute_sim_hash();
    ack(
        "finalize_sandbox_death",
        "Sandbox death finalized".to_owned(),
        host.sim_hash(),
    )
}

/// Replays a stored spectator fight by replay ID.
pub fn handle_replay_spectator_fight(host: &SimHost, replay_id: &str) -> Reply {
    if let Some(found) = host.practice_fights.get(&replay_id.to_owned()) {
        return Reply::FightPlayback(found.clone());
    }
    if let Some(last) = host.last_fight.as_ref() {
        return Reply::FightPlayback(last.clone());
    }
    err(
        "replay_not_found",
        format!("Spectator fight replay '{replay_id}' not found"),
    )
}

fn ack(action: &str, message: String, state_hash: u64) -> Reply {
    Reply::ActionAck {
        action: action.to_owned(),
        message,
        state_hash: U64Str::from_u64(state_hash),
        audio_cues: vec![AudioCue::UiClick {
            cue_id: "ui_confirm".to_owned(),
        }],
    }
}

fn err(code: &str, message: impl Into<String>) -> Reply {
    Reply::Error {
        error: WireError {
            code: code.to_owned(),
            message: message.into(),
        },
    }
}
