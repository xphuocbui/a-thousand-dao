//! Sculpt NPC divine operations (10 of 25 `god_mode_op`).

use serde_json::{Value, json};
use sim_core::{IdKey, ItemId};
use sim_data::ItemRecord;
use sim_rules::cultivation::ladder::stage_first_level;
use sim_state::{MoneyCause, parse_prefixed_id};

use crate::SimHost;

use super::{
    GodModeArgs, capture_divine_checkpoint, holder_of, log_divine_event, parse_living_person,
};

const MAX_STONES_OP: f64 = 1_000_000_000.0;

pub(super) fn exec_npc_op(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    match args.op.trim() {
        "grant_stones" => op_grant_stones(host, args, take_checkpoint),
        "drain_stones" => op_drain_stones(host, args, take_checkpoint),
        "spawn_item" => op_spawn_item(host, args, take_checkpoint),
        "transfer_artifact" => op_transfer_artifact(host, args, take_checkpoint),
        "advance_realm" => op_advance_realm(host, args, take_checkpoint),
        "grant_technique" => op_grant_technique(host, args, take_checkpoint),
        "restore_vitality" => op_restore_vitality(host, args, take_checkpoint),
        "adjust_lifespan" => op_adjust_lifespan(host, args, take_checkpoint),
        "edit_trait" => op_edit_trait(host, args, take_checkpoint),
        "trigger_tribulation" => op_trigger_tribulation(host, args, take_checkpoint),
        other => Err(("unknown_god_op", format!("Unknown NPC op '{other}'."))),
    }
}

fn op_grant_stones(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let amt = args.amount.unwrap_or(500.0);
    if !amt.is_finite() || amt <= 0.0 || amt > MAX_STONES_OP {
        return Err(("invalid_amount", format!("Invalid stone amount {amt}.")));
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "grant_stones");
    }
    let holder = holder_of(host, pid);
    let minted = host
        .db
        .ledger
        .mint(&holder, amt, &MoneyCause::Custom("god_mode".to_owned()))
        .map_err(|e| ("ledger_error", e.to_string()))?;
    log_divine_event(
        host,
        "divine_grant_stones",
        vec![pid.to_string()],
        format!("Divine decree granted {minted:.0} spirit stones to {pid}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("granted {minted:.0} LT to {pid}"))
}

fn op_drain_stones(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let req_amt = args.amount.unwrap_or(10.0);
    if !req_amt.is_finite() || req_amt <= 0.0 || req_amt > MAX_STONES_OP {
        return Err(("invalid_amount", format!("Invalid drain amount {req_amt}.")));
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "drain_stones");
    }
    let holder = holder_of(host, pid);
    let bal = host.db.ledger.balance(&holder).max(0.0);
    let amt = req_amt.min(bal);
    let burned = if amt > 0.0 {
        host.db
            .ledger
            .burn(&holder, amt, &MoneyCause::Custom("god_mode".to_owned()))
            .map_err(|e| ("ledger_error", e.to_string()))?
    } else {
        0.0
    };
    log_divine_event(
        host,
        "divine_drain_stones",
        vec![pid.to_string()],
        format!("Divine decree drained {burned:.0} spirit stones from {pid}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("drained {burned:.0} LT from {pid}"))
}

fn op_spawn_item(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let template = args.text.map(str::trim).unwrap_or("");
    if template.is_empty() {
        return Err((
            "missing_template",
            "spawn_item requires template_id.".to_owned(),
        ));
    }
    let qty = args.amount.unwrap_or(1.0).clamp(1.0, 99.0);
    let catalog_hit = host.game_data.as_deref().and_then(|gd| {
        if let Some(d) = gd.combat_items.get_by_key(template) {
            Some((d.name.clone(), "artifact".to_owned(), 100.0))
        } else if let Some(d) = gd.named_items.get_by_key(template) {
            Some((
                d.name.clone(),
                "artifact".to_owned(),
                250.0 * f64::from(d.grade.max(1)),
            ))
        } else if let Some(d) = gd.items_recipes.recipes.get_by_key(template) {
            Some((d.name.clone(), "pill".to_owned(), d.price.max(20.0)))
        } else if let Some(d) = gd.items_herbs.herbs.get_by_key(template) {
            Some((d.name.clone(), "herb".to_owned(), d.base_value.max(5.0)))
        } else if let Some(d) = gd.items_materials.get_by_key(template) {
            Some((d.name.clone(), "material".to_owned(), d.base_value.max(5.0)))
        } else if let Some(d) = gd.items_treasures.get_by_key(template) {
            Some((d.name.clone(), "treasure".to_owned(), 150.0))
        } else if let Some(d) = gd.crafting_talismans.talismans.get_by_key(template) {
            Some((d.name_en.clone(), "talisman".to_owned(), 20.0))
        } else if let Some(d) = gd.crafting_diagrams.diagrams.get_by_key(template) {
            Some((d.name.clone(), "diagram_manual".to_owned(), 60.0))
        } else {
            gd.items_cong_phap
                .templates
                .get_by_key(template)
                .map(|d| (d.name.clone(), "manual".to_owned(), 80.0))
        }
    });
    let Some((item_name, kind, base_val)) = catalog_hit else {
        return Err((
            "unknown_template",
            format!("Unknown item template '{template}'."),
        ));
    };
    if take_checkpoint {
        capture_divine_checkpoint(host, "spawn_item");
    }
    let raw_iid = host.db.alloc_id("items");
    let Some(iid) = ItemId::from_raw(raw_iid) else {
        return Err(("alloc_failed", "Item ID allocation failed.".to_owned()));
    };
    let rec = ItemRecord {
        id: iid.to_string(),
        template_id: Some(template.to_owned()),
        name: Some(item_name.clone()),
        kind: Some(kind),
        owner_id: Some(pid.to_string()),
        qty: Some(qty),
        tier: Some(1),
        grade: Some(0),
        value: Some(base_val),
        ..ItemRecord::default()
    };
    host.db.upsert_item(iid, rec);
    log_divine_event(
        host,
        "divine_spawn_item",
        vec![pid.to_string()],
        format!("Divine decree manifested {qty:.0}x {item_name} for {pid}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("spawned {iid} ({template} x{qty:.0}) for {pid}"))
}

fn op_transfer_artifact(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let raw_item = args.secondary_id.or(args.text).map(str::trim).unwrap_or("");
    let Some(iid) = parse_prefixed_id::<ItemId>("i", raw_item) else {
        return Err(("unknown_item", format!("Unknown item '{raw_item}'.")));
    };
    let old_owner = match host.db.items.get(iid) {
        Some(it) => {
            if it.consigned == Some(true) || it.reserved == Some(true) {
                return Err((
                    "item_locked",
                    format!("Item '{raw_item}' is consigned or reserved."),
                ));
            }
            it.owner_id.clone()
        }
        None => return Err(("unknown_item", format!("Unknown item '{raw_item}'."))),
    };
    if take_checkpoint {
        capture_divine_checkpoint(host, "transfer_artifact");
    }
    if let Some(old_s) = old_owner
        && let Ok(old_pid) = old_s.parse::<sim_core::PersonId>()
        && let Some(op) = host.db.people.get_mut(old_pid)
        && let Some(Value::Object(eq)) = op.equipped.as_mut()
    {
        let iid_s = iid.to_string();
        eq.retain(|_, v| v.as_str() != Some(iid_s.as_str()));
    }
    host.db
        .set_item_owner(iid, Some(pid.to_string()))
        .map_err(|e| ("transfer_failed", e.to_string()))?;
    log_divine_event(
        host,
        "divine_transfer_artifact",
        vec![pid.to_string()],
        format!("Divine decree transferred {iid} to {pid}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("transferred {iid} to {pid}"))
}

fn op_advance_realm(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let max_realm = host
        .game_data
        .as_deref()
        .map_or(4_i64, |gd| gd.realms.len().saturating_sub(1) as i64);
    let cur_realm = host.db.people.get(pid).map_or(0, |p| p.realm_index);
    let target_realm = args.amount.map_or((cur_realm + 1).min(max_realm), |r| {
        (r.floor() as i64).clamp(0, max_realm)
    });
    if take_checkpoint {
        capture_divine_checkpoint(host, "advance_realm");
    }
    let first_lvl = host
        .game_data
        .as_deref()
        .map_or(target_realm * 3 + 1, |gd| {
            stage_first_level(gd, target_realm, 0)
        });
    if let Some(p) = host.db.people.get_mut(pid) {
        let delta_r = (target_realm - p.realm_index).max(0);
        p.realm_index = target_realm;
        p.stage = 0;
        p.level = first_lvl.max(p.level);
        p.level_peak = p.level_peak.max(p.level);
        p.tu_vi = 0.0;
        p.tree_points = Some(p.tree_points.unwrap_or(0) + delta_r * 2);
    }
    log_divine_event(
        host,
        "divine_advance_realm",
        vec![pid.to_string()],
        format!("Divine decree elevated {pid} to realm {target_realm}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("advanced {pid} to realm {target_realm}"))
}

fn op_grant_technique(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let tech_id = args.text.map(str::trim).unwrap_or("");
    if tech_id.is_empty() {
        return Err((
            "missing_technique_id",
            "grant_technique requires technique_id.".to_owned(),
        ));
    }
    let valid_tech = host.game_data.as_deref().is_some_and(|gd| {
        gd.items_cong_phap.templates.get_by_key(tech_id).is_some()
            || gd.combat_arts.get_by_key(tech_id).is_some()
    });
    if !valid_tech {
        return Err((
            "unknown_technique",
            format!("Unknown technique '{tech_id}'."),
        ));
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "grant_technique");
    }
    if let Some(p) = host.db.people.get_mut(pid) {
        p.techniques.insert(
            tech_id.to_owned(),
            sim_data::records_entities::PersonTechRecord {
                id: Some(tech_id.to_owned()),
                level: Some(1),
                source: Some("god_mode".to_owned()),
                ..sim_data::records_entities::PersonTechRecord::default()
            },
        );
    }
    log_divine_event(
        host,
        "divine_grant_technique",
        vec![pid.to_string()],
        format!("Divine decree bestowed technique {tech_id} upon {pid}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("granted technique {tech_id} to {pid}"))
}

fn op_restore_vitality(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    if take_checkpoint {
        capture_divine_checkpoint(host, "restore_vitality");
    }
    if let Some(p) = host.db.people.get_mut(pid) {
        p.vitality = 1.0;
        p.dan_doc = (p.dan_doc - 25.0).max(0.0);
        p.tam_ma = (p.tam_ma - 20.0).max(0.0);
    }
    log_divine_event(
        host,
        "divine_restore_vitality",
        vec![pid.to_string()],
        format!("Divine grace restored full vitality to {pid}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("restored vitality of {pid}"))
}

fn op_adjust_lifespan(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let delta = args.amount.unwrap_or(20.0);
    if !delta.is_finite() || delta.abs() > 5_000.0 {
        return Err(("invalid_amount", format!("Invalid lifespan delta {delta}.")));
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "adjust_lifespan");
    }
    let next_bonus = if let Some(p) = host.db.people.get_mut(pid) {
        let cur = p.lifespan_bonus;
        let next = (cur + delta).clamp(-500.0, 10_000.0);
        p.lifespan_bonus = next;
        next
    } else {
        0.0
    };
    log_divine_event(
        host,
        "divine_adjust_lifespan",
        vec![pid.to_string()],
        format!(
            "Divine decree shifted lifespan of {pid} by {delta:+.0}y (bonus={next_bonus:+.0})."
        ),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("adjusted lifespan of {pid} by {delta:+.0}y"))
}

fn op_edit_trait(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let trait_id = args.text.map(str::trim).unwrap_or("");
    let valid = !trait_id.is_empty()
        && !trait_id.starts_with("__")
        && host.game_data.as_deref().is_some_and(|gd| {
            gd.traits.get_by_key(trait_id).is_some()
                || gd.traits.iter().any(|(_, _, td)| td.id == trait_id)
        });
    if !valid {
        return Err(("unknown_trait", format!("Unknown trait '{trait_id}'.")));
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "edit_trait");
    }
    let add = args.flag.unwrap_or(true);
    if let Some(p) = host.db.people.get_mut(pid) {
        let t_val = Value::String(trait_id.to_owned());
        if add {
            if !p.traits.contains(&t_val) {
                p.traits.push(t_val);
            }
        } else {
            p.traits.retain(|v| v.as_str() != Some(trait_id));
        }
    }
    log_divine_event(
        host,
        "divine_edit_trait",
        vec![pid.to_string()],
        format!(
            "Divine decree {} trait {trait_id} on {pid}.",
            if add { "bestowed" } else { "removed" }
        ),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!(
        "{} trait {trait_id} on {pid}",
        if add { "added" } else { "removed" }
    ))
}

fn op_trigger_tribulation(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let Some(gd) = host.game_data.clone() else {
        return Err((
            "no_data",
            "GameData required to run tribulation.".to_owned(),
        ));
    };
    let Some(person_snap) = host.db.people.get(pid).cloned() else {
        return Err(("unknown_person", format!("Unknown person '{pid}'.")));
    };
    let realm_idx = person_snap.realm_index.max(0);
    let Some(step) = sim_combat::tribulation_rules::step_for_realm(&gd, realm_idx).or_else(|| {
        sim_combat::tribulation_rules::step_for_realm(&gd, realm_idx.saturating_sub(1))
    }) else {
        return Err((
            "no_tribulation_step",
            format!("No tribulation defined for realm {realm_idx}."),
        ));
    };
    let (k, lib) = crate::views::fight::fight_compile::get_or_compile_combat_env(&gd)
        .map_err(|e| ("compile_failed", e))?;
    let player_prof = crate::views::fight::fight_compile::compile_person_profile_with_env(
        &person_snap,
        &host.db,
        &gd,
        &k,
        &lib,
        crate::views::fight::fight_compile::CompileGraphs::default(),
    )
    .map_err(|e| ("compile_failed", e))?;
    let pool = sim_combat::tribulation_rules::bosses_for_step(&gd, &step.id);
    if pool.is_empty() {
        return Err((
            "no_bosses",
            format!("No tribulation bosses for step '{}'.", step.id),
        ));
    }
    let trib_id = sim_combat::tribulation_rules::compute_tribulation_id(
        host.seed as i64,
        &pid.to_string(),
        &step.id,
        0,
    );
    let drawn =
        sim_combat::tribulation_rules::draw_waves_for_step(&pool, step.wave_count.max(1), trib_id);
    let mut waves_in = Vec::with_capacity(drawn.len());
    for (wi, boss) in drawn.iter().enumerate() {
        let (m_eff, _, _) = sim_combat::tribulation::effective_pool_mult(
            boss.boss_pool_mult,
            step.pool_ramp,
            wi + 1,
            step.m_cap,
        );
        let mut kb = k.clone();
        let b_prof = sim_combat::tribulation_rules::compile_tribulation_boss(
            boss,
            step.to_realm_index.max(0) as usize,
            m_eff,
            &mut kb,
            &lib,
        )
        .map_err(|e| ("boss_compile_failed", e))?;
        waves_in.push(sim_combat::tribulation::TribulationBossWave {
            boss_id: boss.id.clone(),
            profile: b_prof,
        });
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "trigger_tribulation");
    }
    let params = sim_combat::tribulation::TribulationRunParams {
        world_seed: host.seed as i64,
        tribulation_id: trib_id,
        start_vitality: person_snap.vitality.clamp(0.1, 1.0),
        rest_pulses: step.rest_pulses,
        ..sim_combat::tribulation::TribulationRunParams::default()
    };
    let run = sim_combat::tribulation::run_tribulation(&player_prof, &waves_in, &params, &k);
    let is_player = host.db.ledger.player_id() == Some(pid);
    if run.survived {
        let choices = sim_combat::tribulation_rules::reward_choices_from_bosses(&drawn);
        if is_player && !choices.is_empty() {
            let c_json: Vec<Value> = choices
                .iter()
                .map(|c| {
                    json!({
                        "reward_id": c.reward_id,
                        "kind": c.kind,
                        "template": c.template,
                        "qty": c.qty,
                        "rarity": c.rarity,
                        "label": c.label,
                        "summary": c.summary,
                    })
                })
                .collect();
            host.session.pending_tribulation_reward = json!({
                "source": "god_mode",
                "person_id": pid.to_string(),
                "step_id": step.id,
                "waves_cleared": run.waves_cleared,
                "choices": c_json,
                "year": host.year,
                "season": host.season,
            });
        }
        if let Some(p) = host.db.people.get_mut(pid) {
            p.vitality = (p.vitality - 0.15).clamp(0.1, 1.0);
        }
    } else if is_player {
        if let Some(p) = host.db.people.get_mut(pid) {
            p.vitality = (p.vitality - 0.55).clamp(0.05, 1.0);
        }
    } else {
        let _ = host.db.set_person_alive(pid, false);
    }
    let outcome = if run.survived {
        "survived"
    } else {
        "struck down"
    };
    log_divine_event(
        host,
        "divine_trigger_tribulation",
        vec![pid.to_string()],
        format!(
            "Heavenly tribulation ({}, {}/{} waves) descended upon {pid} and was {outcome}.",
            step.name, run.waves_cleared, run.wave_count
        ),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!(
        "tribulation ({}) on {pid}: {outcome} ({}/{} waves)",
        step.id, run.waves_cleared, run.wave_count
    ))
}
