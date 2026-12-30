//! Playthrough lifecycle, NewGame, in-memory save-slot metadata, possession, and sandbox handlers.
//!
//! Strictly zero filesystem I/O: `SaveToSlot` records metadata in memory and emits `TTD2` base64
//! bytes for desktop FS / Web OPFS persistence; `LoadFromSlot` delegates host byte retrieval to
//! `Command::LoadTtd2` (never touches disk).

use std::collections::BTreeMap;
use std::sync::{Mutex, OnceLock};

use serde_json::{Value, json};
use sim_api::{AudioCue, Reply, SaveSlotDto, U64Str, WireError};
use sim_core::{EventId, OrdMap, PersonId, PlaceId};
use sim_data::EventRecord;
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb, parse_prefixed_id};

use crate::SimHost;
use crate::actions::turn_cult::{PlayerDeathSettlement, settle_player_death_world_effects};
use crate::save::{SaveMeta, encode_base64};
use crate::save_world::{WorldSaveInput, encode_world_ttd2};
use crate::ticker::helpers::bump_state_revision;

pub use crate::lifecycle_new_game::{
    D7_PLAYER_PRESETS, DEFAULT_D7_PLAYER_PRESET, DEFAULT_D7_PORTRAIT_KEY,
    apply_player_preset_to_person, auto_match_d7_player_preset, handle_new_game,
    lookup_d7_player_preset, resolve_d7_player_preset,
};
pub(crate) use crate::lifecycle_new_game::{
    NewGameRequest, apply_custom_birth_to_person, handle_new_game_with_opts,
};

#[path = "lifecycle_replay.rs"]
mod lifecycle_replay;

type SlotEntry = (u64, SaveSlotDto);
type SlotMap = BTreeMap<(u64, String), SlotEntry>;

fn slot_registry() -> &'static Mutex<SlotMap> {
    static REG: OnceLock<Mutex<SlotMap>> = OnceLock::new();
    REG.get_or_init(|| Mutex::new(SlotMap::new()))
}

/// Evicts all in-memory save slot metadata owned by `host_uid` (called by `SimHost::drop`).
pub(crate) fn clear_slots_for_host(host_uid: u64) {
    if let Ok(mut reg) = slot_registry().lock() {
        reg.retain(|&(h, _), _| h != host_uid);
    }
}

/// Returns recorded in-memory save slot metadata for `host_uid`.
#[must_use]
pub fn list_memory_slots_for_host(host_uid: u64) -> Vec<SaveSlotDto> {
    slot_registry()
        .lock()
        .map(|reg| {
            reg.iter()
                .filter(|((h, _), _)| *h == host_uid)
                .map(|(_, (_, dto))| dto.clone())
                .collect()
        })
        .unwrap_or_default()
}

/// Returns recorded in-memory save slot metadata for the most recent host matching `seed`
/// (scoped to a single `host_uid` so concurrent hosts sharing a seed never aggregate, `RC5B-P2-04`).
#[must_use]
pub fn list_memory_slots(seed: u64) -> Vec<SaveSlotDto> {
    slot_registry()
        .lock()
        .map(|reg| {
            let latest_host = reg
                .iter()
                .filter(|(_, (s, _))| *s == seed)
                .map(|((h, _), _)| *h)
                .max();
            let Some(host_uid) = latest_host else {
                return Vec::new();
            };
            reg.iter()
                .filter(|((h, _), (s, _))| *h == host_uid && *s == seed)
                .map(|(_, (_, dto))| dto.clone())
                .collect()
        })
        .unwrap_or_default()
}

pub(crate) use crate::ticker::helpers_state::{
    is_sandbox_authorized, is_sandbox_latched, sync_observer_session_mode,
};

fn resolve_person_local_market_pool(db: &WorldDb, pid: PersonId) -> Option<MarketKey> {
    let reg_id = db
        .people
        .get(pid)?
        .location_id
        .as_deref()
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        .and_then(|lid| db.places.get(lid))?
        .region_id
        .as_deref()?;
    let mk_key = sim_world::economy::world_economy::market_of_region(db, reg_id);
    let msid = mk_key.strip_prefix("mk:").unwrap_or(mk_key.as_str());
    let cand = (!msid.is_empty()).then(|| MarketKey(msid.to_owned()))?;
    db.ledger
        .pool_keys()
        .iter()
        .any(|k| k == &cand)
        .then_some(cand)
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
        year: host.year,
        season: host.season,
        seed: host.seed.to_string(),
        label: display_label.clone(),
    };
    // RC15-5B-40 (`IC-W15-M3-03`) & RC16-1B-P1-04: sync clock, fight counter, and diagram preset.
    host.sync_persisted_host_fields();
    // RC15-5B-37: persist "no pending event" as the v1 `{}` shape (`y200_prestate.json`),
    // preserving the exact pre-save `pending_event` value so `sim_hash()` stays invariant (`RC-W4R6-06`).
    let no_event = !crate::actions::story::has_real_pending_event(&host.session.pending_event);
    let prev_pending_event =
        no_event.then(|| std::mem::replace(&mut host.session.pending_event, json!({})));
    // A#9: strip `__divine_*` keys during TTD2 serialization while preserving live checkpoints.
    let saved_cp_keys = crate::god_mode::take_divine_checkpoint_keys(&mut host.session);
    let input = WorldSaveInput {
        year: host.year,
        season: host.season,
        seed: host.seed,
        rng_state: host.rng.state(),
        frontend: &host.frontend,
        session: &host.session,
        db: &host.db,
    };
    let encoded = encode_world_ttd2(&meta, &input);
    crate::god_mode::restore_divine_checkpoint_keys(&mut host.session, saved_cp_keys);
    if let Some(prev) = prev_pending_event {
        host.session.pending_event = prev;
    }
    match encoded {
        Ok(archive) => {
            let raw_len = if archive.len() >= 14 {
                u32::from_le_bytes([archive[10], archive[11], archive[12], archive[13]])
            } else {
                0
            };
            let player_opt = host
                .session
                .player_id
                .parse::<sim_core::PersonId>()
                .ok()
                .and_then(|pid| host.db.people.get(pid));
            let sandbox_mode = is_sandbox_authorized(&host.session, &host.db);
            if let Ok(mut reg) = slot_registry().lock() {
                reg.insert(
                    (host.host_uid, clean_slot.to_owned()),
                    (
                        host.seed,
                        SaveSlotDto {
                            slot_id: clean_slot.to_owned(),
                            label: display_label,
                            year: host.year,
                            season: host.season,
                            seed: U64Str::from_u64(host.seed),
                            byte_len: u32::try_from(archive.len()).unwrap_or(u32::MAX),
                            schema_version: 1,
                            is_autosave: clean_slot.starts_with("autosave"),
                            playthrough_mode: Some(host.session.playthrough_mode.clone()),
                            sandbox_mode: Some(sandbox_mode),
                            realm_index: player_opt.map(|p| p.realm_index as i32),
                            stage: player_opt.map(|p| p.stage as i32),
                        },
                    ),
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
        reg.remove(&(host.host_uid, clean_slot.to_owned()));
    }
    ack(
        "delete_save_slot",
        format!("Host deletion requested for slot '{clean_slot}'"),
        host.sim_hash(),
    )
}

fn clear_all_pending_modals(host: &mut SimHost) {
    host.session.pending_event = Value::Null;
    sim_story::events::pulse::clear_pending_event(&mut host.db);
    host.session.pending_meta = serde_json::Value::Null;
    host.session.pending_mercy = serde_json::Value::Null;
    host.session.pending_perk_offer.clear();
    host.session.pending_perk_context.clear();
    host.perk_offer_resumed_from_load = false;
    host.session.pending_way_glimpse = serde_json::Value::Null;
    host.session.pending_tribulation_reward = serde_json::Value::Null;
}

/// Switches playthrough conclusion state (`retire_peacefully` checks pinnacle realm + level cap
/// and blocks on open modals; standard ending requires `life_over`).
pub fn handle_end_playthrough(host: &mut SimHost, retire_peacefully: bool) -> Reply {
    if retire_peacefully && host.observer_mode {
        return err("observer_mode", "Action disabled while in observer mode.");
    }
    let player_snap = host
        .session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| host.db.people.get(pid).cloned());
    if retire_peacefully {
        if host.session.life_over || player_snap.as_ref().is_none_or(|p| !p.alive) {
            return err(
                "life_already_over",
                "Cannot retire peacefully after life has ended.",
            );
        }
        if let Some(modal) = crate::actions::guards::highest_open_modal(&host.session, &host.db) {
            let (code, msg) = crate::actions::guards::modal_blocker_code_msg(modal);
            return err(code, msg);
        }
        let player_id = host.db.ledger.player_id();
        if let Some(blocker) =
            crate::ticker::helpers::detect_blocker(&host.session, &host.db, player_id)
        {
            return err(
                "pending_blocker",
                format!("Resolve '{}' before retiring.", blocker.title),
            );
        }
        let (max_realm, lvl_cap) = host.game_data.as_deref().map_or((4_i64, 110_i64), |gd| {
            (
                gd.realms.len().saturating_sub(1) as i64,
                sim_rules::cultivation::ladder::level_cap(gd),
            )
        });
        let (realm, level) = player_snap
            .as_ref()
            .map_or((0_i64, 0_i64), |p| (p.realm_index, p.level));
        if realm < max_realm || level < lvl_cap {
            return err("not_at_pinnacle", "not_at_pinnacle");
        }
    } else if !host.session.life_over {
        return err("no_succession_waiting", "No succession is waiting to end.");
    }
    let snap = (
        host.db.clone(),
        host.session.clone(),
        host.observer_mode,
        host.watched_targets.clone(),
    );
    if let Some(ref person) = player_snap
        && person.alive
        && !host.session.life_over
    {
        // Peaceful retirement is NOT ascension (`ascended = false`, `RC505-P0-20`, `RC16-5B-17`).
        crate::ticker::helpers::helpers_player::credit_player_death_karma_checked(
            &host.db,
            host.game_data.as_deref(),
            &mut host.session,
            person,
            false,
        );
    }
    let continue_succession = retire_peacefully && host.session.playthrough_mode == "continue";
    let mut post_death_seed_toast = String::new();
    if let Some(old_pid) = host.db.ledger.player_id() {
        let pre_targets = (!continue_succession).then(|| {
            crate::actions::observer::collect_post_death_seed_targets(
                &host.db,
                &host.session,
                old_pid,
            )
        });
        let death_cause = if retire_peacefully {
            "peaceful_retirement"
        } else {
            "playthrough_ended"
        };
        let estate = host.db.ledger.balance(&Holder::Player);
        if retire_peacefully {
            if let Some(p) = host.db.people.get_mut(old_pid) {
                p.death_cause = Some(death_cause.to_owned());
                p.death_year = Some(i64::from(host.year));
                p.estate_at_death = Some(json!(estate));
                p.extras
                    .insert("death_season".to_owned(), json!(host.season));
                let ms = p.player_milestones.get_or_insert_with(|| json!({}));
                if let Some(obj) = ms.as_object_mut() {
                    obj.insert("player_peaceful_retirement".to_owned(), Value::Bool(true));
                }
            }
            let _ = host.db.set_person_alive(old_pid, false);
        }
        // The settlement cancels any sealing job itself (ink refund + unreserve); clearing it
        // here first would strand the reserved materials.
        // RC14-5B-10: Continue-mode peaceful retirement defers estate/abode/beast teardown for
        // heir succession (`game_session.gd:9502-9537`); non-continue/ended settles & detaches.
        settle_player_death_world_effects(PlayerDeathSettlement {
            db: &mut host.db,
            gd: host.game_data.as_deref(),
            pid: old_pid,
            year: host.year,
            season: host.season,
            cause: death_cause,
            killer_id: None,
            defer_for_continue_heir: continue_succession,
            ties_cfg: Some(&host.ticker_rt.ties_cfg),
            econ_cfg: host.ticker_rt.cached_econ_cfg.as_ref(),
        });
        if !continue_succession {
            if let Some(ref targets) = pre_targets {
                let locale = host.settings.locale.clone();
                let obs_cap = |k: &str, fb: usize| {
                    host.game_data
                        .as_deref()
                        .and_then(|g| g.observer_mode.caps.get(k)?.as_i64())
                        .map_or(fb, |v| v.max(1) as usize)
                };
                post_death_seed_toast =
                    crate::actions::observer::apply_post_death_observer_watchlist_seed(
                        &mut host.db,
                        &mut host.watched_targets,
                        old_pid,
                        targets,
                        obs_cap("watchlist_npcs", 32),
                        obs_cap("watchlist_sects", 8),
                        &locale,
                    );
            }
            let local_pool = resolve_person_local_market_pool(&host.db, old_pid);
            let _ = host.db.ledger.settle_player_fractional_remainder(
                local_pool.as_ref(),
                &MoneyCause::Custom("possess_rounding".to_owned()),
            );
            if let Err(e) = host.db.try_switch_player(None) {
                (
                    host.db,
                    host.session,
                    host.observer_mode,
                    host.watched_targets,
                ) = snap;
                host.beasts_cache.invalidate();
                return err(
                    "ledger_invariant",
                    format!("Failed to detach player ledger state: {e}"),
                );
            }
        }
        if retire_peacefully {
            let raw_eid = host.db.alloc_id("events");
            if let Some(eid) = EventId::from_u32(raw_eid) {
                host.db.upsert_event(
                    eid,
                    EventRecord {
                        id: eid.to_string(),
                        year: i64::from(host.year),
                        season: i64::from(host.season),
                        event_type: Some("player_peaceful_retirement".to_owned()),
                        kind: Some("player_peaceful_retirement".to_owned()),
                        text: format!("Retired peacefully at pinnacle cultivation ({old_pid})."),
                        news: Some(true),
                        people: vec![Value::String(old_pid.to_string())],
                        ..EventRecord::default()
                    },
                );
            }
        }
    }
    clear_all_pending_modals(host);
    host.session.season_time_used = 0.0;
    bump_state_revision(&mut host.db);
    if continue_succession {
        host.session.life_over = true;
        host.session.playthrough_status = "succession".to_owned();
        host.session.epitaph = "Retired peacefully at pinnacle cultivation.".to_owned();
        host.recompute_sim_hash();
        return ack(
            "end_playthrough",
            "Retired peacefully; ready for heir succession.".to_owned(),
            host.sim_hash(),
        );
    }
    // RC16-5B-01 / IC-W16-M4-01: clear `life_over`, `epitaph`, `last_death` on observer detach.
    host.session.life_over = false;
    host.session.epitaph.clear();
    host.session.last_death.clear();
    host.session.player_id.clear();
    host.session.playthrough_status = "ended".to_owned();
    host.observer_mode = true;
    {
        let obs = host
            .db
            .world
            .w_observer_state
            .get_or_insert_with(OrdMap::new);
        obs.insert(
            "detached_origin".to_owned(),
            Value::String("post_death".to_owned()),
        );
    }
    sync_observer_session_mode(&mut host.db, &host.session, true);
    host.recompute_sim_hash();
    let base_msg = if retire_peacefully {
        "Retired peacefully; detached to observer mode."
    } else {
        "Playthrough ended; detached to observer mode."
    };
    let msg = if post_death_seed_toast.is_empty() {
        base_msg.to_owned()
    } else {
        format!("{base_msg} {post_death_seed_toast}")
    };
    ack("end_playthrough", msg, host.sim_hash())
}

/// Transfers active player control and ledger `Holder::Player` to a living NPC.
pub fn handle_possess_npc(host: &mut SimHost, person_id: &str) -> Reply {
    // RC14-5B-09: block whenever a player is embodied, regardless of `observer_mode`.
    if !host.session.player_id.is_empty() {
        return err(
            "already_embodied",
            "Detach to Observer Mode before possessing another cultivator.",
        );
    }
    if !is_sandbox_authorized(&host.session, &host.db) {
        return err(
            "needs_sandbox_consent",
            "Enable sandbox mode before possessing a cultivator.",
        );
    }
    let Ok(target) = person_id.trim().parse::<PersonId>() else {
        return err("invalid_person", format!("Invalid person ID '{person_id}'"));
    };
    let Some((is_ascended, is_alive, is_beast, is_compacted, empty_name)) =
        host.db.people.get(target).map(|p| {
            (
                p.extras.get("ascended").and_then(Value::as_bool) == Some(true),
                p.alive,
                p.is_beast,
                p.cast_compacted == Some(true)
                    || p.compacted == Some(true)
                    || p.extras.get("archived_stub").and_then(Value::as_bool) == Some(true),
                p.name.trim().is_empty(),
            )
        })
    else {
        return err("not_found", format!("Person '{person_id}' not found"));
    };
    if is_ascended {
        return err(
            "already_ascended",
            format!("Cannot possess '{person_id}': already ascended beyond the mortal realm."),
        );
    }
    if !is_alive {
        return err(
            "dead_person",
            format!("Cannot possess deceased person '{person_id}'"),
        );
    }
    if is_beast {
        return err("target_is_beast", "Cannot possess a Spirit Beast.");
    }
    if is_compacted {
        return err("target_compacted", "Cannot possess a compacted record.");
    }
    if empty_name {
        return err("invalid_person", "Cannot possess an unnamed NPC stub.");
    }
    if let Err(e) = host.db.can_switch_player(Some(target)) {
        return err(
            "ledger_invariant",
            format!("Failed to possess cultivator ledger state: {e}"),
        );
    }
    let snap = (host.db.clone(), host.session.clone(), host.observer_mode);
    if let Some(old_pid) = host.db.ledger.player_id() {
        let _ = sim_world::auctions::cleanup_for_detach(&mut host.db, old_pid);
    }
    let local_pool = resolve_person_local_market_pool(&host.db, target);
    if let Err(e) = host.db.try_switch_player(Some(target)) {
        (host.db, host.session, host.observer_mode) = snap;
        host.beasts_cache.invalidate();
        return err(
            "ledger_invariant",
            format!("Failed to possess cultivator ledger state: {e}"),
        );
    }
    // IC-W14-M1-04 / RC14-5B-09: settle fractional NPC purse remainder so `Holder::Player`
    // starts as exact whole stones and later death finalization leaves `dead_non_player_lt_nz == 0`.
    let _ = host.db.ledger.settle_player_fractional_remainder(
        local_pool.as_ref(),
        &MoneyCause::Custom("possess_rounding".to_owned()),
    );
    let target_realm = host
        .db
        .people
        .get(target)
        .map_or(0, |p| p.realm_index.max(0));
    let gd_arc = host.game_data.clone();
    if let Some(p) = host.db.people.get_mut(target) {
        p.season_time_used = Some(0.0);
        if p.home_id.as_deref().is_none_or(str::is_empty) {
            // RC15-5B-27: oracle `game_session.gd:14450` falls back to the current location.
            p.home_id.clone_from(&p.location_id);
        }
        p.extras.shift_remove("travel_job");
        if let Some(Value::Object(ag)) = p.agent.as_mut() {
            ag.remove("travel");
            let is_traveling = ag
                .get("state")
                .and_then(Value::as_str)
                .is_some_and(|st| st.eq_ignore_ascii_case("traveling") || st == "STATE_TRAVELING");
            if is_traveling {
                ag.insert(
                    "state".to_owned(),
                    Value::String("IDLE_CULTIVATING".to_owned()),
                );
            }
        }
        // RC16-5B-01: oracle starter guards (`game_session.gd:14456-14474`).
        if let Some(gd) = gd_arc.as_deref() {
            if p.known_diagrams.is_empty()
                && let Some((_, _, d)) = gd
                    .crafting_diagrams
                    .diagrams
                    .iter()
                    .find(|(_, _, d)| d.grade <= 1)
            {
                p.known_diagrams.push(json!({"id": d.id, "level": 1}));
            }
            if p.tree_nodes.is_empty() {
                let lc = sim_rules::character::LinhCan::from_person(p);
                let strongest = ["kim", "moc", "thuy", "hoa", "tho"]
                    .into_iter()
                    .max_by(|a, b| lc.purity(a).total_cmp(&lc.purity(b)))
                    .unwrap_or("moc");
                if let Some(&start_nid) = gd
                    .dao_do_map
                    .starts
                    .get(&strongest.to_owned())
                    .or_else(|| gd.dao_do_map.starts.values().next())
                {
                    p.tree_nodes.push(start_nid);
                }
            }
        }
    }
    crate::ticker::helpers_cycles::release_possessed_npc_arcs(
        &mut host.db,
        &mut host.ticker_rt.claims,
        host.year,
        host.season,
        target,
        host.game_data.as_deref(),
    );
    host.session.player_id = target.to_string();
    // RC16-5B-01: clear ALL per-character knowledge keys before seeding the new host's baseline.
    for k in ["places", "known", "found", "crossed", "clues"] {
        host.session.knowledge.shift_remove(&k.to_owned());
    }
    crate::ticker::helpers_state::seed_initial_map_knowledge(
        &mut host.db,
        &mut host.session,
        host.game_data.as_deref(),
        target,
    );
    host.session.season_time_used = 0.0;
    host.session.life_over = false;
    host.session.playthrough_status = "active".to_owned();
    host.session.epitaph.clear();
    host.session.last_death.clear();
    host.session.k_new_this_life = 0;
    host.session.start_realm_this_life = target_realm;
    host.session.is_heir_life = false;
    host.session.recognition_used = 0;
    clear_all_pending_modals(host);
    host.session.cheated = true;
    host.observer_mode = false;
    host.session.playthrough_mode = "sandbox".to_owned();
    if let Some(obs) = host.db.world.w_observer_state.as_mut() {
        obs.insert("detached_origin".to_owned(), Value::String(String::new()));
    }
    sync_observer_session_mode(&mut host.db, &host.session, false);
    crate::ticker::helpers_cycles::unlock_observer_milestone_at(
        &mut host.db,
        "first_possession",
        Some(host.year),
        Some(host.season),
        None,
    );
    bump_state_revision(&mut host.db);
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
    host.session.cheated = true;
    sync_observer_session_mode(
        &mut host.db,
        &host.session,
        host.session.player_id.is_empty() || host.session.playthrough_status == "observer",
    );
    bump_state_revision(&mut host.db);
    host.recompute_sim_hash();
    ack(
        "enable_sandbox_mode",
        "Sandbox mode enabled".to_owned(),
        host.sim_hash(),
    )
}

/// Finalizes sandbox death state transition (refuses outside sandbox, detached/ended, or
/// living host; marks `prior_player = true` and resets `season_time_used`, `RC14-5B-10`).
pub fn handle_finalize_sandbox_death(host: &mut SimHost) -> Reply {
    if !is_sandbox_authorized(&host.session, &host.db) {
        return err("not_sandbox", "not_sandbox");
    }
    // RC15-5B-01: real sandbox deaths (`old_age`, tribulation/backlash) leave
    // `playthrough_status == "ended"`, so that status must NOT reject finalization. An already
    // detached host is rejected by the ledger/session player checks below.
    let Some(old_pid) = host.db.ledger.player_id() else {
        return err("no_player", "No active sandbox host to finalize.");
    };
    if host.session.player_id.is_empty() {
        return err("no_player", "No active sandbox host to finalize.");
    }
    if host.db.people.get(old_pid).is_some_and(|p| p.alive) {
        return err(
            "host_alive",
            "Cannot finalize sandbox death while embodied host is alive.",
        );
    }
    let snap = (host.db.clone(), host.session.clone(), host.observer_mode);
    if let Some(p) = host.db.people.get_mut(old_pid) {
        p.extras
            .insert("prior_player".to_owned(), Value::Bool(true));
    }
    settle_player_death_world_effects(PlayerDeathSettlement {
        db: &mut host.db,
        gd: host.game_data.as_deref(),
        pid: old_pid,
        year: host.year,
        season: host.season,
        cause: "sandbox_death",
        killer_id: None,
        defer_for_continue_heir: false,
        ties_cfg: Some(&host.ticker_rt.ties_cfg),
        econ_cfg: host.ticker_rt.cached_econ_cfg.as_ref(),
    });
    let local_pool = resolve_person_local_market_pool(&host.db, old_pid);
    let _ = host.db.ledger.settle_player_fractional_remainder(
        local_pool.as_ref(),
        &MoneyCause::Custom("possess_rounding".to_owned()),
    );
    if let Err(e) = host.db.try_switch_player(None) {
        (host.db, host.session, host.observer_mode) = snap;
        host.beasts_cache.invalidate();
        return err(
            "ledger_invariant",
            format!("Failed to finalize sandbox death ledger state: {e}"),
        );
    }
    host.session.player_id.clear();
    host.session.season_time_used = 0.0;
    clear_all_pending_modals(host);
    host.observer_mode = true;
    host.session.life_over = false;
    host.session.epitaph.clear();
    host.session.last_death.clear();
    host.session.playthrough_status = "observer".to_owned();
    sync_observer_session_mode(&mut host.db, &host.session, true);
    bump_state_revision(&mut host.db);
    host.recompute_sim_hash();
    ack(
        "finalize_sandbox_death",
        "Sandbox death finalized".to_owned(),
        host.sim_hash(),
    )
}

/// Replays a stored spectator fight by replay ID (reconstructing persisted descriptors on miss).
pub fn handle_replay_spectator_fight(host: &SimHost, replay_id: &str) -> Reply {
    if let Some(found) = host.practice_fights.get(&replay_id.to_owned()) {
        return Reply::FightPlayback(found.clone());
    }
    if (replay_id.is_empty() || replay_id == "last")
        && let Some(last) = host.last_fight.as_ref()
    {
        return Reply::FightPlayback(last.clone());
    }
    lifecycle_replay::reconstruct_spectator_replay(host, replay_id)
}

/// Evaluates ADR-0007 observer auto-pause triggers purely read-only over events in
/// `prev_event_max..db.events.next_id()` (zero DB/RNG mutations).
pub fn evaluate_observer_auto_pause_readonly(
    db: &sim_state::WorldDb,
    ap: &sim_state::AutoPauseState,
    prev_event_max: u32,
) -> Vec<sim_api::ObserverPauseEventDto> {
    crate::ticker::helpers::evaluate_observer_auto_pause_readonly(db, ap, prev_event_max)
}

fn ack(action: &str, message: String, state_hash: u64) -> Reply {
    Reply::ActionAck {
        action: action.to_owned(),
        message,
        state_hash: U64Str::from_u64(state_hash),
        audio_cues: vec![AudioCue::UiClick {
            cue_id: "button_click".to_owned(),
        }],
        craft_outcome: None,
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
