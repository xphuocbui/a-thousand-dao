//! Observer mode, storyteller presets, watchlists, and replay pins.
//!
//! Formation diagram and Fight Prep handlers live in `observer_diagrams.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_data::DataVal;
use sim_world::auctions::cleanup_for_detach;

use crate::actions::{ActionCtx, ack, err, parse_person_id, parse_place_id, parse_sect_id};
use crate::views::resolve_person_id;

#[path = "observer_diagrams.rs"]
mod observer_diagrams;
#[path = "observer_fuel.rs"]
mod observer_fuel;
pub use observer_diagrams::{
    place_diagram_art, raise_diagram, set_diagram, set_diagram_lay, set_fight_prep,
};
pub use observer_fuel::charge_formation_lay_fuel;
pub(crate) use observer_fuel::charge_formation_lay_fuel_with_sheet;

const VALID_GUARD_MODES: &[&str] = &[
    "auto",
    "always",
    "hp_le_50",
    "hp_le_30",
    "hp_lt_50",
    "hp_lt_25",
    "qi_ge_25",
    "qi_ge_40",
    "qi_ge_65",
    "foe_hp_le_35",
    "cleanse_any",
    "after_6s",
    "manual",
];

/// Canonical storyteller presets matching `assets/data/observer_mode.json`.
pub const VALID_STORYTELLER_PRESETS: &[&str] = &[
    "standard",
    "peaceful_dao",
    "turbulent_jianghu",
    "cataclysmic_chaos",
];

/// Re-export of canonical storyteller preset normalizer owned by `ticker::helpers_cycles`.
pub(crate) use crate::ticker::helpers_cycles::normalize_storyteller_preset;

fn sync_observer_state_to_db(ctx: &mut ActionCtx<'_>) {
    let obs = ctx
        .db
        .world
        .w_observer_state
        .get_or_insert_with(Default::default);
    let mut wt_obj = serde_json::Map::new();
    let mut npcs: Vec<Value> = obs
        .get("watchlist_npcs")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let mut sects: Vec<Value> = obs
        .get("watchlist_sects")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let mut arcs: Vec<Value> = obs
        .get("watchlist_arcs")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let push_uniq = |dst: &mut Vec<Value>, id: &str| {
        if !dst.iter().any(|v| entry_matches_id(v, id)) {
            dst.push(Value::String(id.to_owned()));
        }
    };
    for (k, v) in ctx.watched_targets.iter() {
        wt_obj.insert(k.clone(), Value::String(v.clone()));
        match v.as_str() {
            "person" => push_uniq(&mut npcs, k),
            "sect" => push_uniq(&mut sects, k),
            "arc" => push_uniq(&mut arcs, k),
            _ => {}
        }
    }
    obs.insert("watched_targets".to_owned(), Value::Object(wt_obj));
    obs.insert("watchlist_npcs".to_owned(), Value::Array(npcs));
    obs.insert("watchlist_sects".to_owned(), Value::Array(sects));
    obs.insert("watchlist_arcs".to_owned(), Value::Array(arcs));
    obs.insert(
        "pinned_replays".to_owned(),
        Value::Array(
            ctx.pinned_replays
                .iter()
                .map(|r| Value::String(r.clone()))
                .collect(),
        ),
    );
}

fn entry_matches_id(v: &Value, clean_id: &str) -> bool {
    if v.as_str() == Some(clean_id) {
        return true;
    }
    let Some(obj) = v.as_object() else {
        return false;
    };
    ["id", "person_id", "pid", "sect_id", "arc_id", "target_id"]
        .iter()
        .any(|k| obj.get(*k).and_then(Value::as_str) == Some(clean_id))
}

/// Removes `clean_id` from all legacy v1 observer watchlist/memorial arrays (`RC16-5A-15`).
fn prune_unwatched_from_db(ctx: &mut ActionCtx<'_>, clean_id: &str) {
    let Some(obs) = ctx.db.world.w_observer_state.as_mut() else {
        return;
    };
    for key in [
        "watchlist_npcs",
        "watchlist_sects",
        "watchlist_arcs",
        "memorials",
    ] {
        if let Some(Value::Array(arr)) = obs.get_mut(key) {
            arr.retain(|v| !entry_matches_id(v, clean_id));
        }
    }
    if let Some(Value::Object(stars)) = obs.get_mut("watchlist_stars") {
        stars.remove(clean_id);
    }
}

/// Returns `true` when sandbox/God Mode actions are authorized (`playthrough_mode == "sandbox"`
/// or imported v1 `w_observer_state["sandbox_latched"] == true`, `RC16-5A-30`).
pub(crate) fn has_sandbox_consent(
    session: &sim_state::SessionState,
    db: &sim_state::WorldDb,
) -> bool {
    session.playthrough_mode == "sandbox"
        || db
            .world
            .w_observer_state
            .as_ref()
            .and_then(|m| m.get("sandbox_latched"))
            .and_then(Value::as_bool)
            == Some(true)
}

fn observer_cap(ctx: &ActionCtx<'_>, key: &str, fallback: usize) -> usize {
    ctx.game_data
        .and_then(|gd| gd.observer_mode.caps.get(key))
        .and_then(DataVal::as_i64)
        .map_or(fallback, |v| v.max(1) as usize)
}

pub fn set_observer_mode(enabled: bool, detach: bool, ctx: &mut ActionCtx<'_>) -> Reply {
    if !enabled && !detach {
        let alive = parse_person_id(&ctx.session.player_id)
            .and_then(|pid| ctx.db.people.get(pid))
            .is_some_and(|p| p.alive);
        if ctx.session.player_id.is_empty() || !alive {
            return err("no_player", "No living player character to resume.");
        }
    }
    let eff_enabled = enabled || detach;
    let needs_detach_check = detach && !ctx.session.player_id.is_empty();
    let needs_blocker_check =
        !ctx.session.life_over && ((eff_enabled && !*ctx.observer_mode) || needs_detach_check);
    if needs_blocker_check {
        if !ctx.session.pending_perk_offer.is_empty() {
            return err("perk_waiting", "Claim your pending perk first.");
        }
        if crate::actions::has_pending_value(&ctx.session.pending_way_glimpse) {
            return err("glimpse_waiting", "Resolve your pending Way glimpse first.");
        }
        if crate::actions::has_pending_value(&ctx.session.pending_tribulation_reward) {
            return err(
                "pending_tribulation_reward",
                "Claim your pending Heavenly Tribulation reward before detaching.",
            );
        }
        // RC5A-P1-04: Ignore empty/shell `pending_event` objects consistently.
        if crate::actions::story::has_real_pending_event(&ctx.session.pending_event) {
            return err("event_waiting", "Resolve pending events before detaching.");
        }
        if crate::actions::has_pending_value(&ctx.session.pending_mercy) {
            return err("mercy_waiting", "Choose mercy outcome before detaching.");
        }
        if let Some(pid) = parse_person_id(&ctx.session.player_id)
            && let Some(p) = ctx.db.people.get(pid)
        {
            // RC16-5A-32 (`game_session.gd:15188-15241`): active Phù Bảo `sealing_job` is
            // auto-cancelled cleanly during living detach; only non-sealing multi-season jobs block.
            let has_non_seal_multi = p
                .extras
                .get("multi_job")
                .and_then(Value::as_object)
                .is_some_and(|m| {
                    !m.is_empty() && m.get("kind").and_then(Value::as_str) != Some("seal_phu_bao")
                });
            if has_non_seal_multi {
                return err(
                    "multi_action_active",
                    "Finish or cancel the active multi-season action before detaching.",
                );
            }
        }
    }
    // RC16-5A-32: enforce the 32-NPC watchlist cap BEFORE committing a living detach when the
    // detached player is not already watched (`game_session.gd:15189-15199`).
    let prev_opt_pre = if detach {
        ctx.db
            .ledger
            .player_id()
            .or_else(|| parse_person_id(&ctx.session.player_id))
    } else {
        None
    };
    let was_dead = detach
        && (ctx.session.life_over
            || prev_opt_pre
                .and_then(|prev| ctx.db.people.get(prev))
                .is_some_and(|p| !p.alive));
    if detach
        && !was_dead
        && let Some(prev) = prev_opt_pre
    {
        let prev_key = prev.to_string();
        if !ctx.watched_targets.contains_key(&prev_key) {
            let cap = observer_cap(ctx, "watchlist_npcs", 32);
            let watched_npcs = ctx
                .watched_targets
                .values()
                .filter(|k| k.as_str() == "person")
                .count();
            if watched_npcs >= cap {
                return err(
                    "watchlist_full",
                    format!(
                        "Watchlist cap ({cap}) reached; remove a watched cultivator before detaching."
                    ),
                );
            }
        }
    }
    if detach {
        let detach_err =
            |e: sim_core::SimError| err("ledger_invariant", format!("Detach failed: {e}"));
        if !was_dead
            && ctx.db.ledger.player_id().is_some()
            && let Err(e) = ctx.db.can_switch_player(None)
        {
            return detach_err(e);
        }
        let detach_snap = (
            ctx.db.clone(),
            ctx.session.clone(),
            *ctx.observer_mode,
            ctx.watched_targets.clone(),
        );
        *ctx.observer_mode = eff_enabled;
        if ctx.session.life_over {
            ctx.session.pending_event = Value::Null;
            ctx.session.pending_mercy = Value::Null;
            ctx.session.pending_perk_offer.clear();
            ctx.session.pending_way_glimpse = Value::Null;
            ctx.session.pending_tribulation_reward = Value::Null;
        }
        if let Some(prev) = prev_opt_pre {
            let is_dead =
                ctx.session.life_over || ctx.db.people.get(prev).is_some_and(|p| !p.alive);
            if is_dead {
                // RC5A-P0-11: settle death & Formula H purse before detaching player.
                crate::actions::turn_cult::settle_player_death_world_effects(
                    crate::actions::turn_cult::PlayerDeathSettlement {
                        db: ctx.db,
                        gd: ctx.game_data,
                        pid: prev,
                        year: ctx.year,
                        season: ctx.season,
                        cause: "detached_after_death",
                        killer_id: None,
                        defer_for_continue_heir: false,
                        ties_cfg: None,
                        econ_cfg: None,
                    },
                );
            } else {
                let _ = crate::actions::refining::cancel_sealing_job_inner(ctx.db, prev);
                let _ = cleanup_for_detach(ctx.db, prev);
                // RC16-5A-32 (`game_session.gd:15230-15241`): re-anchor nourished Natal Treasure.
                let abs_s = ctx.abs_season();
                if let Some(p) = ctx.db.people.get_mut(prev)
                    && p.natal_item_id.as_deref().is_some_and(|s| !s.is_empty())
                {
                    let cur_seasons = p.natal_seasons.unwrap_or(0.0).round().max(0.0) as i64;
                    let paused = p.natal_paused.unwrap_or(false)
                        || p.extras.get("natal_paused").and_then(Value::as_bool) == Some(true);
                    p.natal_base_seasons = Some(cur_seasons);
                    p.natal_anchor_season = Some(if paused { -1 } else { abs_s });
                    p.natal_seasons = Some(0.0);
                }
            }
            ctx.watched_targets
                .insert(prev.to_string(), "person".to_owned());
            if let Some(p) = ctx.db.people.get_mut(prev) {
                p.observer_watched = Some(true);
            }
            sync_observer_state_to_db(ctx);
            if ctx.db.ledger.player_id().is_some()
                && let Err(e) = ctx.db.try_switch_player(None)
            {
                (
                    *ctx.db,
                    *ctx.session,
                    *ctx.observer_mode,
                    *ctx.watched_targets,
                ) = detach_snap;
                return detach_err(e);
            }
        }
        ctx.session.player_id.clear();
        // RC16-5A-04 (`IC-W16-M4-01`): clear `life_over` & `epitaph` on detach so Observer mode
        // is never trapped behind a permanent `LifeOver` modal.
        ctx.session.life_over = false;
        ctx.session.epitaph.clear();
        // Preserve original `playthrough_mode` (`one_life` / `continue` / `sandbox`).
        ctx.session.playthrough_status = "observer".to_owned();
        let origin_str = if was_dead { "post_death" } else { "living" };
        ctx.db
            .world
            .w_observer_state
            .get_or_insert_with(Default::default)
            .insert(
                "detached_origin".to_owned(),
                Value::String(origin_str.to_owned()),
            );
        crate::lifecycle::sync_observer_session_mode(ctx.db, ctx.session, true);
        crate::ticker::helpers::bump_state_revision(ctx.db);
    } else {
        *ctx.observer_mode = eff_enabled;
        // Preserve `one_life` / `continue` / `sandbox` instead of overwriting with `"mortal"`.
        if ctx.session.playthrough_mode.is_empty() {
            ctx.session.playthrough_mode = "one_life".to_owned();
        }
        // RC15-5A-02: resuming embodied play under bypass_caps (legacy/imported state) is a cheat.
        let bypass_active = ctx
            .db
            .world
            .w_storyteller_rules
            .as_ref()
            .and_then(|r| r.get("bypass_caps"))
            .and_then(Value::as_bool)
            == Some(true);
        if !eff_enabled && (bypass_active || ctx.session.playthrough_mode == "sandbox") {
            ctx.session.cheated = true;
            ctx.session.playthrough_mode = "sandbox".to_owned();
        }
        let has_player = !ctx.session.player_id.trim().is_empty();
        if has_player {
            // RC18-5A-01 (`IC-W18-M3-01`): non-detached peek on a living playthrough must never
            // overwrite `playthrough_status` to `"observer"` or flip `session_mode` to readonly.
            if ctx.session.playthrough_status.is_empty()
                || ctx.session.playthrough_status == "observer"
            {
                ctx.session.playthrough_status = "active".to_owned();
            }
            if ctx.db.world.w_observer_state.is_some() {
                crate::lifecycle::sync_observer_session_mode(ctx.db, ctx.session, false);
                crate::ticker::helpers::bump_state_revision(ctx.db);
            }
        } else {
            ctx.session.playthrough_status =
                if eff_enabled { "observer" } else { "active" }.to_owned();
            if ctx.db.world.w_observer_state.is_some() || eff_enabled {
                crate::lifecycle::sync_observer_session_mode(ctx.db, ctx.session, eff_enabled);
                crate::ticker::helpers::bump_state_revision(ctx.db);
            }
        }
    }
    ack(
        "set_observer_mode",
        format!("observer={eff_enabled} detach={detach}"),
    )
}

/// Adds or removes a watch target in `db.world.w_observer_state` & `p.observer_watched`
/// while whitelisting valid `watch_kind` values and enforcing caps (`RC5A-P1-21`).
pub fn observer_watch(
    watch_kind: &str,
    target_id: &str,
    watched: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let norm_kind = match watch_kind.trim() {
        "npc" | "person" => "person",
        "sect" => "sect",
        "place" => "place",
        "auction" => "auction",
        "arc" => "arc",
        other => {
            return err(
                "invalid_watch_kind",
                format!("Unsupported watch_kind '{other}'."),
            );
        }
    };
    let clean_id = target_id.trim();
    if clean_id.is_empty() {
        return err("not_found", "watch target cannot be empty");
    }
    let exists = match norm_kind {
        "person" => parse_person_id(clean_id).is_some_and(|p| ctx.db.people.get(p).is_some()),
        "sect" => parse_sect_id(clean_id).is_some_and(|s| ctx.db.sects.get(s).is_some()),
        "place" => parse_place_id(clean_id).is_some_and(|l| ctx.db.places.get(l).is_some()),
        "auction" => ctx.db.auctions.iter().any(|(_, a)| a.id == clean_id),
        "arc" => ctx.db.world.w_npc_arcs.as_ref().is_some_and(|m| {
            ["active", "arcs"].iter().any(|k| {
                m.get(*k).and_then(Value::as_array).is_some_and(|arr| {
                    arr.iter().any(|a| {
                        a.get("arc_id")
                            .or_else(|| a.get("id"))
                            .and_then(Value::as_str)
                            == Some(clean_id)
                    })
                })
            })
        }),
        _ => false,
    };
    let in_watchlist = ctx.watched_targets.contains_key(clean_id)
        || ctx.db.world.w_observer_state.as_ref().is_some_and(|obs| {
            ["watchlist_npcs", "watchlist_sects", "watchlist_arcs"]
                .iter()
                .any(|k| {
                    obs.get(*k)
                        .and_then(Value::as_array)
                        .is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(clean_id)))
                })
                || obs
                    .get("memorials")
                    .and_then(Value::as_array)
                    .is_some_and(|arr| {
                        arr.iter().any(|v| {
                            v.get("person_id")
                                .or_else(|| v.get("id"))
                                .and_then(Value::as_str)
                                == Some(clean_id)
                        })
                    })
        });
    if !exists && (watched || !in_watchlist) {
        return err("not_found", format!("watch target '{clean_id}' not found"));
    }
    if watched {
        if !ctx.watched_targets.contains_key(clean_id) {
            let kind_cap = match norm_kind {
                "person" => observer_cap(ctx, "watchlist_npcs", 32),
                "sect" => observer_cap(ctx, "watchlist_sects", 8),
                "arc" => observer_cap(ctx, "watchlist_arcs", 16),
                _ => 16,
            };
            let kind_count = ctx
                .watched_targets
                .values()
                .filter(|k| k.as_str() == norm_kind)
                .count();
            if kind_count >= kind_cap {
                return err(
                    "watchlist_full",
                    format!("Watchlist cap ({kind_cap}) reached for '{norm_kind}'."),
                );
            }
        }
        ctx.watched_targets
            .insert(clean_id.to_owned(), norm_kind.to_owned());
        if norm_kind == "person"
            && let Some(pid) = parse_person_id(clean_id)
            && let Some(p) = ctx.db.people.get_mut(pid)
        {
            p.observer_watched = Some(true);
        }
    } else {
        ctx.watched_targets.shift_remove(&clean_id.to_owned());
        if norm_kind == "person"
            && let Some(pid) = parse_person_id(clean_id)
            && let Some(p) = ctx.db.people.get_mut(pid)
        {
            p.observer_watched = None;
        }
        prune_unwatched_from_db(ctx, clean_id);
    }
    sync_observer_state_to_db(ctx);
    if !watched {
        prune_unwatched_from_db(ctx, clean_id);
    }
    ack("observer_watch", format!("{clean_id}: watched={watched}"))
}

fn descriptor_replay_id(v: &Value) -> Option<&str> {
    v.get("replay_id")
        .or_else(|| v.get("id"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
}

/// Pins or unpins a combat replay ID, persisting into `db.world.w_observer_state` (`RC5A-P1-21`, `RC17-5A-04`).
pub fn observer_pin_replay(replay_id: &str, pinned: bool, ctx: &mut ActionCtx<'_>) -> Reply {
    let clean_id = replay_id.trim();
    if clean_id.is_empty() {
        return err("replay_not_found", "empty replay_id");
    }
    if pinned {
        let key_present = ctx.pinned_replays.iter().any(|r| r == clean_id);
        let in_host = ctx.known_replay_ids.iter().any(|r| r == clean_id);
        let in_db = ctx
            .db
            .world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get("replays"))
            .and_then(Value::as_array)
            .is_some_and(|arr| {
                arr.iter()
                    .any(|v| descriptor_replay_id(v) == Some(clean_id))
            });
        let found_desc = ctx.db.world.w_observer_state.as_ref().and_then(|obs| {
            ["replay_descriptors", "pinned_replay_descriptors"]
                .iter()
                .find_map(|key| {
                    obs.get(*key)
                        .and_then(Value::as_array)?
                        .iter()
                        .find(|v| descriptor_replay_id(v) == Some(clean_id))
                        .cloned()
                })
        });
        if !key_present && !in_host && !in_db && found_desc.is_none() {
            return err("replay_not_found", format!("replay '{clean_id}' not found"));
        }
        if !key_present {
            let max_pins = observer_cap(ctx, "pinned_replays", 8);
            if ctx.pinned_replays.len() >= max_pins {
                return err(
                    "pin_cap_reached",
                    format!("Pinned replay cap ({max_pins}) reached."),
                );
            }
            ctx.pinned_replays.push(clean_id.to_owned());
        }
        if let Some(desc) = found_desc {
            let obs = ctx
                .db
                .world
                .w_observer_state
                .get_or_insert_with(Default::default);
            let mut archived = obs
                .get("pinned_replay_descriptors")
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            if !archived
                .iter()
                .any(|v| descriptor_replay_id(v) == Some(clean_id))
            {
                archived.push(desc);
                obs.insert(
                    "pinned_replay_descriptors".to_owned(),
                    Value::Array(archived),
                );
            }
        }
    } else {
        ctx.pinned_replays.retain(|r| r != clean_id);
        if let Some(obs) = ctx.db.world.w_observer_state.as_mut()
            && let Some(Value::Array(archived)) = obs.get_mut("pinned_replay_descriptors")
        {
            archived.retain(|v| descriptor_replay_id(v) != Some(clean_id));
        }
    }
    sync_observer_state_to_db(ctx);
    ack(
        "observer_pin_replay",
        format!("{clean_id}: pinned={pinned}"),
    )
}

/// Configures storyteller preset/dials while gating `bypass_caps`/`sandbox` strictly on sandbox
/// consent (`playthrough_mode == "sandbox" || sandbox_latched`), whitelisting dial override keys,
/// and monotonically latching `sandbox_latched` + `cheated` (`RC5A-P1-12`, `RC16-5A-30`).
pub fn set_storyteller_rules(
    preset: &str,
    overrides: std::collections::BTreeMap<String, String>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(canon) = normalize_storyteller_preset(preset) else {
        return err(
            "invalid_preset",
            format!("invalid storyteller preset '{preset}'"),
        );
    };
    let sandbox_consent = has_sandbox_consent(ctx.session, ctx.db);
    // RC15-5A-02 / RC16-5A-30: Read-Only Observer (no sandbox consent) cannot activate sandbox/bypass_caps.
    let is_observer = ctx.session.player_id.trim().is_empty()
        && (*ctx.observer_mode || ctx.session.playthrough_mode == "observer");
    let wants_bypass = canon == "sandbox"
        || overrides
            .get("bypass_caps")
            .is_some_and(|v| matches!(v.trim(), "true" | "1"));
    if wants_bypass && !sandbox_consent {
        return if is_observer {
            err(
                "needs_sandbox_consent",
                "Enable sandbox mode before activating bypass_caps or sandbox storyteller rules.",
            )
        } else {
            err(
                "forbidden_in_mortal",
                "Storyteller sandbox/bypass_caps rules are forbidden in Mortal mode.",
            )
        };
    }
    // RC16-5A-30: Whitelist storyteller dial keys against `gd.observer_mode.storyteller_rules["bounds"]`
    // (fallback canonical set) so unknown bogus keys never pollute `w_storyteller_rules`.
    let gd_bounds = ctx
        .game_data
        .and_then(|gd| gd.observer_mode.storyteller_rules.get("bounds"))
        .and_then(DataVal::as_map);
    const FALLBACK_DIALS: &[&str] = &[
        "mortality_mult",
        "breakthrough_mult",
        "qi_mult",
        "war_mult",
        "arc_tempo_mult",
        "crisis_freq_mult",
        "bt_chance_mult",
        "trib_lethality_mult",
        "econ_mult",
    ];
    for k in overrides.keys() {
        if k == "bypass_caps" {
            continue;
        }
        let known = gd_bounds.map_or_else(
            || FALLBACK_DIALS.contains(&k.as_str()),
            |b| b.contains_key(k) || FALLBACK_DIALS.contains(&k.as_str()),
        );
        if !known {
            return err(
                "invalid_override_key",
                format!("Unknown storyteller override key '{k}'."),
            );
        }
    }
    if wants_bypass {
        ctx.session.cheated = true;
        let obs = ctx
            .db
            .world
            .w_observer_state
            .get_or_insert_with(Default::default);
        obs.insert("sandbox_latched".to_owned(), Value::Bool(true));
    } else if !sandbox_consent && !is_observer {
        let start_year = ctx
            .db
            .world
            .w_meta
            .as_ref()
            .and_then(|m| m.get("start_year"))
            .and_then(Value::as_i64)
            .or_else(|| {
                ctx.db
                    .world
                    .w_world_ledgers
                    .as_ref()
                    .and_then(|l| l.get("w_meta"))
                    .and_then(|m| m.get("start_year"))
                    .and_then(Value::as_i64)
            })
            .unwrap_or(1200);
        let elapsed_seasons = (i64::from(ctx.year) - start_year) * 4 + i64::from(ctx.season);
        if elapsed_seasons > 4 || !overrides.is_empty() {
            ctx.session.cheated = true;
        }
    }

    let mut rules =
        crate::ticker::helpers_cycles::storyteller_rules_for_preset_with_gd(ctx.game_data, canon);
    for (k, v) in &overrides {
        let trimmed = v.trim();
        if k == "bypass_caps" {
            let b = matches!(trimmed, "true" | "1");
            rules.insert(k.clone(), Value::Bool(b));
        } else if let Ok(num) = trimmed.parse::<f64>()
            && num.is_finite()
        {
            let (lo, hi) = gd_bounds
                .and_then(|b| b.get(k)?.as_list())
                .and_then(|arr| Some((arr.first()?.as_f64()?, arr.get(1)?.as_f64()?)))
                .unwrap_or(match k.as_str() {
                    "arc_tempo_mult" | "crisis_freq_mult" => (0.5, 2.5),
                    _ => (0.5, 2.0),
                });
            rules.insert(k.clone(), json!(num.clamp(lo, hi)));
        }
    }
    ctx.db.world.w_storyteller_rules = Some(rules);
    *ctx.storyteller_preset = canon.to_owned();
    *ctx.storyteller_overrides = overrides.clone();
    let ledgers = ctx
        .db
        .world
        .w_world_ledgers
        .get_or_insert_with(Default::default);
    ledgers.insert(
        "storyteller_preset".to_owned(),
        Value::String(canon.to_owned()),
    );
    let ov_map: serde_json::Map<String, Value> = overrides
        .into_iter()
        .map(|(k, v)| (k, Value::String(v)))
        .collect();
    ledgers.insert("storyteller_overrides".to_owned(), Value::Object(ov_map));
    ack("set_storyteller_rules", format!("preset={canon}"))
}

/// Computes v1 `Diagrams.raise_cost(gd, grade, target_level)` (`crafting/diagrams.gd:223-226`).
pub(super) fn diagram_raise_cost(gd: &sim_data::GameData, grade: usize, target_level: i64) -> f64 {
    const FALLBACK_COST_LT: [f64; 5] = [80.0, 600.0, 4_500.0, 35_000.0, 220_000.0];
    let cfg = &gd.crafting_diagrams.config;
    let base_cost = cfg
        .get("cost_lt")
        .and_then(DataVal::as_list)
        .and_then(|list| {
            let idx = grade.min(list.len().saturating_sub(1));
            list.get(idx).and_then(DataVal::as_f64)
        })
        .unwrap_or_else(|| FALLBACK_COST_LT[grade.min(FALLBACK_COST_LT.len() - 1)]);
    let growth = cfg
        .get("cost_growth")
        .and_then(DataVal::as_f64)
        .unwrap_or(1.8);
    let exp_pow = (target_level - 2).max(0) as i32;
    sim_core::gmath::round(base_cost * sim_core::gmath::pow(growth, f64::from(exp_pow)))
}

pub fn set_art_guard(art_id: &str, guard_mode: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    if !VALID_GUARD_MODES.contains(&guard_mode) {
        return err(
            "invalid_guard_mode",
            format!("Invalid guard mode '{guard_mode}'."),
        );
    }
    if let Some(gd) = ctx.game_data
        && gd.combat_arts.get_by_key(art_id).is_none()
    {
        return err("art_not_in_pool", "art_not_in_pool");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let owned = ctx
        .db
        .people
        .get(pid)
        .is_some_and(|p| observer_diagrams::player_owns_art(p, art_id, ctx));
    if !owned {
        return err("art_not_in_pool", "You do not know that combat art.");
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.insert(
            format!("guard:{art_id}"),
            Value::String(guard_mode.to_owned()),
        );
    }
    ack("set_art_guard", format!("{art_id}: guard={guard_mode}"))
}
