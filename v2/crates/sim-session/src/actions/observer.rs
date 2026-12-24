//! Observer mode, storyteller presets, watchlists, replay pins, and Formation Board commands.

use serde_json::Value;
use sim_api::Reply;
use sim_world::auctions::cleanup_for_detach;

use crate::actions::{ActionCtx, ack, err, parse_person_id, parse_place_id, parse_sect_id};
use crate::views::resolve_person_id;

/// Known valid storyteller presets matching `action_vectors.json`.
pub const VALID_STORYTELLER_PRESETS: &[&str] = &[
    "classic",
    "story",
    "peaceful",
    "turbulent_jianghu",
    "turbulent",
    "chaotic",
    "sandbox",
];

pub fn set_observer_mode(enabled: bool, detach: bool, ctx: &mut ActionCtx<'_>) -> Reply {
    *ctx.observer_mode = enabled;
    if detach {
        if let Some(prev) = ctx.db.ledger.player_id() {
            // Mandatory pre-detach cleanup BEFORE ledger.migrate_player.
            let _ = cleanup_for_detach(ctx.db, prev);
            ctx.db.ledger.migrate_player(Some(prev), None);
        }
        ctx.session.player_id.clear();
        ctx.session.playthrough_mode = "observer".to_owned();
    } else {
        ctx.session.playthrough_mode = if enabled { "observer" } else { "mortal" }.to_owned();
    }
    ack(
        "set_observer_mode",
        format!("observer={enabled} detach={detach}"),
    )
}

pub fn observer_watch(
    watch_kind: &str,
    target_id: &str,
    watched: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let exists = match watch_kind {
        "npc" | "person" => {
            parse_person_id(target_id).is_some_and(|p| ctx.db.people.get(p).is_some())
        }
        "sect" => parse_sect_id(target_id).is_some_and(|s| ctx.db.sects.get(s).is_some()),
        "place" => parse_place_id(target_id).is_some_and(|l| ctx.db.places.get(l).is_some()),
        _ => true,
    };
    if !exists {
        return err("not_found", format!("watch target '{target_id}' not found"));
    }
    if watched {
        ctx.watched_targets
            .insert(target_id.to_owned(), watch_kind.to_owned());
    } else {
        ctx.watched_targets.shift_remove(&target_id.to_owned());
    }
    ack("observer_watch", format!("{target_id}: watched={watched}"))
}

pub fn observer_pin_replay(replay_id: &str, pinned: bool, ctx: &mut ActionCtx<'_>) -> Reply {
    if replay_id.trim().is_empty() {
        return err("replay_not_found", "empty replay_id");
    }
    if pinned {
        let key_present = ctx.pinned_replays.iter().any(|r| r == replay_id);
        let in_db = ctx
            .db
            .world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get("replays"))
            .and_then(Value::as_array)
            .is_some_and(|arr| {
                arr.iter()
                    .any(|v| v.get("id").and_then(Value::as_str) == Some(replay_id))
            });
        if !key_present && !in_db {
            return err(
                "replay_not_found",
                format!("replay '{replay_id}' not found"),
            );
        }
        if !key_present {
            ctx.pinned_replays.push(replay_id.to_owned());
        }
    } else {
        ctx.pinned_replays.retain(|r| r != replay_id);
    }
    ack(
        "observer_pin_replay",
        format!("{replay_id}: pinned={pinned}"),
    )
}

pub fn set_storyteller_rules(
    preset: &str,
    overrides: std::collections::BTreeMap<String, String>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if !VALID_STORYTELLER_PRESETS.contains(&preset) {
        return err(
            "invalid_preset",
            format!("invalid storyteller preset '{preset}'"),
        );
    }
    *ctx.storyteller_preset = preset.to_owned();
    *ctx.storyteller_overrides = overrides.clone();
    let ledgers = ctx
        .db
        .world
        .w_world_ledgers
        .get_or_insert_with(Default::default);
    ledgers.insert(
        "storyteller_preset".to_owned(),
        Value::String(preset.to_owned()),
    );
    let ov_map: serde_json::Map<String, Value> = overrides
        .into_iter()
        .map(|(k, v)| (k, Value::String(v)))
        .collect();
    ledgers.insert("storyteller_overrides".to_owned(), Value::Object(ov_map));
    ack("set_storyteller_rules", format!("preset={preset}"))
}

pub fn set_diagram(preset_slot: &str, diagram_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    if let Some(gd) = ctx.game_data
        && gd
            .crafting_diagrams
            .diagrams
            .get_by_key(diagram_id)
            .is_none()
    {
        return err("unknown_diagram", format!("unknown diagram '{diagram_id}'"));
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let is_known = ctx.db.people.get(pid).is_some_and(|p| {
        p.known_diagrams
            .iter()
            .any(|v| v.as_str() == Some(diagram_id))
            || ctx
                .game_data
                .and_then(|gd| gd.crafting_diagrams.diagrams.get_by_key(diagram_id))
                .is_some_and(|d| d.grade <= 1)
    });
    if !is_known {
        return err("diagram_not_known", "You do not know that formation.");
    }
    *ctx.active_diagram_preset = preset_slot.to_owned();
    update_diagram_field(ctx, preset_slot, |diag| {
        diag.diagram_id = Some(diagram_id.to_owned());
    })
}

pub fn set_diagram_lay(preset_slot: &str, lay_mode: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    update_diagram_field(ctx, preset_slot, |diag| {
        diag.lay_mode = Some(lay_mode.to_owned());
    })
}

pub fn place_diagram_art(
    preset_slot: &str,
    slot_index: u32,
    art_id: Option<&str>,
    condition: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let aid_clean = art_id.map(str::trim).filter(|s| !s.is_empty());
    if let Some(aid) = aid_clean
        && gd.combat_arts.get_by_key(aid).is_none()
    {
        return err("unknown_art", "You have no such art in your slots.");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let diag_id_opt = ctx.db.people.get(pid).and_then(|p| {
        let d = match preset_slot {
            "foreseen" => p.diagram_preset_foreseen.as_ref(),
            "ambush" => p.diagram_preset_ambush.as_ref(),
            _ => p.diagram.as_ref(),
        }?;
        d.diagram_id.clone()
    });
    let Some(diag_id) = diag_id_opt else {
        return err("no_diagram", "Set a formation diagram first.");
    };
    let Some(ddef) = gd.crafting_diagrams.diagrams.get_by_key(&diag_id) else {
        return err("unknown_diagram", format!("Unknown diagram '{diag_id}'."));
    };
    let base_nodes = ddef
        .fields
        .get("nodes")
        .and_then(sim_data::DataVal::as_list)
        .map_or(4, <[sim_data::DataVal]>::len);
    let max_slots = base_nodes.max(1);
    if slot_index as usize >= max_slots {
        return err(
            "invalid_slot",
            format!("Diagram '{diag_id}' only has {max_slots} slot(s)."),
        );
    }
    update_diagram_field(ctx, preset_slot, |diag| {
        let idx = slot_index as usize;
        if diag.slots.len() <= idx {
            diag.slots.resize(
                idx + 1,
                sim_data::records_entities::DiagramSlotRecord::default(),
            );
        }
        diag.slots[idx] = sim_data::records_entities::DiagramSlotRecord {
            art_id: aid_clean.map(str::to_owned),
            condition: condition.map(str::to_owned),
        };
    })
}

pub fn raise_diagram(diagram_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    if gd
        .crafting_diagrams
        .diagrams
        .get_by_key(diagram_id)
        .is_none()
    {
        return err("unknown_diagram", "You do not know that formation.");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let known = ctx.db.people.get(pid).is_some_and(|p| {
        p.known_diagrams
            .iter()
            .any(|v| v.as_str() == Some(diagram_id))
    });
    if !known {
        return err("diagram_not_known", "You do not know that formation.");
    }
    let cur_lv = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.extras.get("diagram_levels"))
        .and_then(|m| m.get(diagram_id))
        .and_then(Value::as_i64)
        .unwrap_or(1);
    let max_lv = ctx
        .db
        .people
        .get(pid)
        .map_or(1, |p| p.realm_index + 2)
        .min(6);
    if cur_lv >= max_lv {
        return err(
            "max_level",
            format!("Diagram '{diagram_id}' is already at max level {max_lv}."),
        );
    }
    let holder = ctx.holder_of(pid);
    let cost = 50.0 * (cur_lv as f64);
    if ctx.db.ledger.balance(&holder) + 1e-9 < cost {
        return err(
            "insufficient_stones",
            "insufficient stones to raise diagram",
        );
    }
    let _ = ctx.db.ledger.burn(
        &holder,
        cost,
        &sim_state::MoneyCause::Custom("raise_diagram".to_owned()),
    );
    let next_lv = cur_lv + 1;
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut levels = p
            .extras
            .get("diagram_levels")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        levels.insert(diagram_id.to_owned(), Value::Number(next_lv.into()));
        p.extras
            .insert("diagram_levels".to_owned(), Value::Object(levels));
        for diag_opt in [
            &mut p.diagram,
            &mut p.diagram_preset_foreseen,
            &mut p.diagram_preset_ambush,
        ] {
            if let Some(d) = diag_opt.as_mut()
                && d.diagram_id.as_deref() == Some(diagram_id)
            {
                d.level = next_lv;
            }
        }
    }
    ack(
        "raise_diagram",
        format!("diagram {diagram_id} raised to Lv.{next_lv}"),
    )
}

pub fn set_art_guard(art_id: &str, guard_mode: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    if let Some(gd) = ctx.game_data
        && gd.combat_arts.get_by_key(art_id).is_none()
    {
        return err("art_not_in_pool", "art_not_in_pool");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.insert(
            format!("guard:{art_id}"),
            Value::String(guard_mode.to_owned()),
        );
    }
    ack("set_art_guard", format!("{art_id}: guard={guard_mode}"))
}

const VALID_PREP_PRESET_SLOTS: &[&str] = &["default", "foreseen", "ambush"];
const VALID_PREP_TALISMAN_KINDS: &[&str] = &[
    "offense_prep",
    "defense_prep",
    "offense",
    "defense",
    "prep_offense",
    "prep_defense",
];

/// Sets or clears fight-prep talismans while validating choice/talisman identifiers.
///
/// Mirrors Godot's `set_fight_prep_choice` (`source_id is required` when `preset_slot` is empty)
/// and `set_fight_prep_talisman` (`kind must be offense_prep or defense_prep` when the slot kind
/// is invalid or no talisman is supplied for a preset). Single-slot kinds (`offense_prep`,
/// `defense_prep`, and aliases) allow `None` to clear that slot; presets (`default`, `foreseen`,
/// `ambush`) require at least one non-empty talisman value.
pub fn set_fight_prep(
    preset_slot: &str,
    offense_talisman: Option<&str>,
    defense_talisman: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let slot = preset_slot.trim();
    if slot.is_empty() {
        return err("invalid_source", "source_id is required");
    }
    let normalized = slot.to_ascii_lowercase();
    let is_preset = VALID_PREP_PRESET_SLOTS.contains(&normalized.as_str());
    let is_kind = VALID_PREP_TALISMAN_KINDS.contains(&normalized.as_str());
    if !is_preset && !is_kind {
        return err("invalid_kind", "kind must be offense_prep or defense_prep");
    }
    let off = offense_talisman.map(str::trim);
    let def = defense_talisman.map(str::trim);
    if off == Some("") || def == Some("") {
        return err("invalid_kind", "kind must be offense_prep or defense_prep");
    }
    if is_preset && off.is_none() && def.is_none() {
        return err("invalid_kind", "kind must be offense_prep or defense_prep");
    }
    let target_preset = if is_preset {
        normalized.as_str()
    } else {
        "default"
    };
    update_diagram_field(ctx, target_preset, |diag| {
        if is_preset {
            diag.offense_talisman = off.map(str::to_owned);
            diag.defense_talisman = def.map(str::to_owned);
        } else if matches!(
            normalized.as_str(),
            "offense_prep" | "offense" | "prep_offense"
        ) {
            diag.offense_talisman = off.map(str::to_owned);
        } else {
            diag.defense_talisman = def.map(str::to_owned);
        }
    })
}

fn update_diagram_field(
    ctx: &mut ActionCtx<'_>,
    preset_slot: &str,
    mutate: impl FnOnce(&mut sim_data::records_entities::PersonDiagramRecord),
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let target = match preset_slot {
        "foreseen" => &mut person.diagram_preset_foreseen,
        "ambush" => &mut person.diagram_preset_ambush,
        _ => &mut person.diagram,
    };
    let diag = target.get_or_insert_with(sim_data::records_entities::PersonDiagramRecord::default);
    mutate(diag);
    ack("formation_update", format!("updated preset {preset_slot}"))
}
