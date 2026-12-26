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
pub use observer_diagrams::{
    place_diagram_art, raise_diagram, set_diagram, set_diagram_lay, set_fight_prep,
};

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
    for (k, v) in ctx.watched_targets.iter() {
        wt_obj.insert(k.clone(), Value::String(v.clone()));
    }
    obs.insert("watched_targets".to_owned(), Value::Object(wt_obj));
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
            let has_multi = p
                .extras
                .get("multi_job")
                .is_some_and(|v| v.as_object().is_some_and(|m| !m.is_empty()));
            let has_seal = p
                .sealing_job
                .as_ref()
                .is_some_and(|v| v.as_object().is_some_and(|m| !m.is_empty()));
            if has_multi || has_seal {
                return err(
                    "multi_action_active",
                    "Finish or cancel the active multi-season action before detaching.",
                );
            }
        }
    }
    *ctx.observer_mode = eff_enabled;
    if detach {
        if ctx.session.life_over {
            ctx.session.pending_event = Value::Null;
            ctx.session.pending_mercy = Value::Null;
            ctx.session.pending_perk_offer.clear();
            ctx.session.pending_way_glimpse = Value::Null;
            ctx.session.pending_tribulation_reward = Value::Null;
        }
        let prev_opt = ctx
            .db
            .ledger
            .player_id()
            .or_else(|| parse_person_id(&ctx.session.player_id));
        if let Some(prev) = prev_opt {
            let is_dead =
                ctx.session.life_over || ctx.db.people.get(prev).is_some_and(|p| !p.alive);
            if is_dead {
                // RC5A-P0-11 (`IC-16(6)`): Run canonical death settlement & Formula H purse
                // clearing BEFORE `switch_player(None)` so `dead_non_player_lt_nz == 0`.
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
            }
            ctx.watched_targets
                .insert(prev.to_string(), "person".to_owned());
            if let Some(p) = ctx.db.people.get_mut(prev) {
                p.observer_watched = Some(true);
            }
            sync_observer_state_to_db(ctx);
            if ctx.db.ledger.player_id().is_some() {
                ctx.db.switch_player(None);
            }
        }
        ctx.session.player_id.clear();
        // Preserve original `playthrough_mode` (`one_life` / `continue` / `sandbox`).
        ctx.session.playthrough_status = "observer".to_owned();
    } else {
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
        ctx.session.playthrough_status = if eff_enabled { "observer" } else { "active" }.to_owned();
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
    if !exists {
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
    }
    sync_observer_state_to_db(ctx);
    ack("observer_watch", format!("{clean_id}: watched={watched}"))
}

/// Pins or unpins a combat replay ID, persisting into `db.world.w_observer_state` (`RC5A-P1-21`).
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
                    .any(|v| v.get("id").and_then(Value::as_str) == Some(clean_id))
            });
        if !key_present && !in_host && !in_db {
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
    } else {
        ctx.pinned_replays.retain(|r| r != clean_id);
    }
    sync_observer_state_to_db(ctx);
    ack(
        "observer_pin_replay",
        format!("{clean_id}: pinned={pinned}"),
    )
}

/// Configures storyteller preset/dials while blocking `bypass_caps`/`sandbox` in Mortal mode
/// and marking `session.cheated = true` on post-startup/custom mortal mutations (`RC5A-P1-12`).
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
    let is_sandbox = ctx.session.playthrough_mode == "sandbox";
    // RC15-5A-02: only a DETACHED observer (no embodied player) escapes the mortal rules; an
    // embodied mortal temporarily viewing in observer mode stays subject to them.
    let is_observer = ctx.session.player_id.trim().is_empty()
        && (*ctx.observer_mode || ctx.session.playthrough_mode == "observer");
    let wants_bypass = canon == "sandbox"
        || overrides
            .get("bypass_caps")
            .is_some_and(|v| matches!(v.trim(), "true" | "1"));
    if wants_bypass && !is_sandbox && !is_observer {
        return err(
            "forbidden_in_mortal",
            "Storyteller sandbox/bypass_caps rules are forbidden in Mortal mode.",
        );
    }
    if !is_sandbox && !is_observer {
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

    let mut rules = crate::ticker::helpers_cycles::storyteller_rules_for_preset(canon);
    for (k, v) in &overrides {
        let trimmed = v.trim();
        if k == "bypass_caps" {
            let b = matches!(trimmed, "true" | "1");
            rules.insert(k.clone(), Value::Bool(b));
        } else if let Ok(num) = trimmed.parse::<f64>()
            && num.is_finite()
        {
            let (lo, hi) = match k.as_str() {
                "arc_tempo_mult" | "crisis_freq_mult" => (0.5, 2.5),
                _ => (0.5, 2.0),
            };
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

/// Burns formation lay fuel (`MoneyCause::Custom("burn_formation")`) for `pid` at live combat
/// entry (`RC14-5A-25`, paired with `RC14-5C-07`). Call AFTER compiling the combat build so
/// `build_diagram_panel_payload` evaluates affordability against the pre-burn purse; returns
/// `true` iff fuel was paid (or `0` needed) for a laid formation, `false` otherwise.
pub(crate) fn charge_formation_lay_fuel(
    db: &mut sim_state::WorldDb,
    gd: &sim_data::GameData,
    pid: sim_core::PersonId,
    is_blind: bool,
    force_diagram_always: bool,
) -> bool {
    use crate::views::fight::fight_compile::fight_compile_extra::{
        diagram_fuel_cost, diagram_level_eff, diagram_open_node_count, parse_known_diagrams,
        resolve_diagram_id, starter_diagram_id,
    };
    use sim_state::{Holder, MoneyCause};

    let Some(person) = db.people.get(pid).cloned() else {
        return false;
    };
    let eff_blind = is_blind
        || person
            .extras
            .get("diagram_blind")
            .or_else(|| person.extras.get("fight_blind"))
            .and_then(Value::as_bool)
            .unwrap_or(false)
        || person
            .extras
            .get("fight_situation")
            .and_then(Value::as_str)
            .is_some_and(|s| s.eq_ignore_ascii_case("blind"));
    let diagram_always = force_diagram_always
        || person
            .extras
            .get("diagram_always")
            .and_then(Value::as_bool)
            .unwrap_or(false);
    let diag = if person.is_player {
        let primary = if eff_blind {
            person.diagram_preset_ambush.as_ref()
        } else {
            person.diagram_preset_foreseen.as_ref()
        };
        let secondary = if eff_blind {
            person.diagram_preset_foreseen.as_ref()
        } else {
            person.diagram_preset_ambush.as_ref()
        };
        primary
            .filter(|d| resolve_diagram_id(d).is_some())
            .or_else(|| secondary.filter(|d| resolve_diagram_id(d).is_some()))
            .or(person.diagram.as_ref())
    } else {
        person
            .diagram
            .as_ref()
            .filter(|d| resolve_diagram_id(d).is_some())
            .or(person.diagram_preset_foreseen.as_ref())
            .or(person.diagram_preset_ambush.as_ref())
    };
    let Some(diag) = diag else {
        return false;
    };
    let Some(did) = resolve_diagram_id(diag) else {
        return false;
    };
    let Some(def) = gd.crafting_diagrams.diagrams.get_by_key(did) else {
        return false;
    };
    if person.is_player {
        let known = parse_known_diagrams(&person);
        if !known.contains_key(did) && did != starter_diagram_id(gd) {
            return false;
        }
    }
    let laid = diag.lay && (diagram_always || !eff_blind);
    if !laid {
        return false;
    }
    let level_eff = diagram_level_eff(gd, &person, diag.level.max(1), def);
    let open_n = diagram_open_node_count(def, level_eff);
    let need = diagram_fuel_cost(gd, open_n, def.grade, level_eff, person.realm_index);
    if need <= 0.0 {
        return true;
    }
    let holder = if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    };
    if db.ledger.balance(&holder) + 1e-9 < need {
        return false;
    }
    db.ledger
        .burn(
            &holder,
            need,
            &MoneyCause::Custom("burn_formation".to_owned()),
        )
        .is_ok()
}
