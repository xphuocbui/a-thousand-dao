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
    if take_checkpoint {
        capture_divine_checkpoint(host, "spawn_item");
    }
    let raw_iid = host.db.alloc_id("items");
    let Some(iid) = ItemId::from_raw(raw_iid) else {
        return Err(("alloc_failed", "Item ID allocation failed.".to_owned()));
    };
    let (item_name, kind, base_val) = host
        .game_data
        .as_deref()
        .and_then(|gd| gd.combat_items.get_by_key(template))
        .map_or_else(
            || (template.to_owned(), "misc".to_owned(), 50.0),
            |def| (def.name.clone(), "artifact".to_owned(), 100.0),
        );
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
    if host.db.items.get(iid).is_none() {
        return Err(("unknown_item", format!("Unknown item '{raw_item}'.")));
    }
    if take_checkpoint {
        capture_divine_checkpoint(host, "transfer_artifact");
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
    if take_checkpoint {
        capture_divine_checkpoint(host, "trigger_tribulation");
    }
    let realm_idx = host
        .db
        .people
        .get(pid)
        .map_or(0, |p| p.realm_index.max(0) as usize);
    let (boss_id, boss_name, waves) = host
        .game_data
        .as_deref()
        .and_then(|gd| {
            let boss = gd
                .tribulation_bosses
                .iter()
                .nth(realm_idx.min(gd.tribulation_bosses.len().saturating_sub(1)))
                .map(|(_, _, b)| (b.id.clone(), b.name.clone()))?;
            let w = gd
                .tribulation_rules
                .config
                .get(&"waves_base".to_owned())
                .and_then(sim_data::DataVal::as_i64)
                .unwrap_or(3)
                + (realm_idx as i64);
            Some((boss.0, boss.1, w))
        })
        .unwrap_or_else(|| {
            (
                "heaven_thunder".to_owned(),
                "Heavenly Lightning".to_owned(),
                3 + realm_idx as i64,
            )
        });
    let is_player = host.db.ledger.player_id() == Some(pid);
    if is_player {
        host.session.pending_tribulation_reward = json!({
            "source": "god_mode",
            "person_id": pid.to_string(),
            "boss_id": boss_id,
            "boss_name": boss_name,
            "waves": waves,
            "year": host.year,
            "season": host.season,
        });
    }
    if let Some(p) = host.db.people.get_mut(pid) {
        p.extras
            .insert("tribulation_queued".to_owned(), Value::Bool(true));
        p.extras.insert(
            "pending_tribulation_boss".to_owned(),
            Value::String(boss_id.clone()),
        );
        p.tree_points = Some(p.tree_points.unwrap_or(0) + 1);
    }
    log_divine_event(
        host,
        "divine_trigger_tribulation",
        vec![pid.to_string()],
        format!(
            "Heavenly tribulation ({boss_name}, {waves} waves) descended upon {pid} by divine decree."
        ),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("triggered tribulation ({boss_id}) on {pid}"))
}
