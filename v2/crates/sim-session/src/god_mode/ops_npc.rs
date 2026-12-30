//! Sculpt NPC divine operations (10 of 25 `god_mode_op`).

use std::sync::Arc;

use serde_json::Value;
use sim_core::ItemId;
use sim_data::{GameData, ItemRecord};
use sim_rules::cultivation::ladder::{points_total, stage_first_level};
use sim_state::{MoneyCause, parse_prefixed_id};

use crate::SimHost;
use crate::worldgen::worldgen_cast_builds::{
    build_named_item_record, build_tech_def_from_template, is_named_item_available, is_unique_named,
};

#[path = "ops_npc_trib.rs"]
mod ops_npc_trib;

use super::{
    GodModeArgs, GodOpOutcome, abs_season, display, holder_of, log_divine_event,
    mark_item_divine_touched, mark_person_divine_touched, parse_living_person,
};

const MAX_STONES_OP: f64 = 1_000_000.0;

pub(super) fn exec_npc_op(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<GodOpOutcome, (&'static str, String)> {
    match args.op.trim() {
        "grant_stones" => op_grant_stones(host, args).map(GodOpOutcome::Applied),
        "drain_stones" => op_drain_stones(host, args),
        "grant_dao_points" => {
            ops_npc_trib::op_grant_dao_points(host, args).map(GodOpOutcome::Applied)
        }
        "grant_mastery_points" => {
            ops_npc_trib::op_grant_mastery_points(host, args).map(GodOpOutcome::Applied)
        }
        "spawn_item" => op_spawn_item(host, args).map(GodOpOutcome::Applied),
        "transfer_artifact" => op_transfer_artifact(host, args).map(GodOpOutcome::Applied),
        "advance_realm" => op_advance_realm(host, args),
        "grant_technique" => op_grant_technique(host, args),
        "restore_vitality" => {
            ops_npc_trib::op_restore_vitality(host, args).map(GodOpOutcome::Applied)
        }
        "adjust_lifespan" => {
            ops_npc_trib::op_adjust_lifespan(host, args).map(GodOpOutcome::Applied)
        }
        "edit_trait" => ops_npc_trib::op_edit_trait(host, args).map(GodOpOutcome::Applied),
        "trigger_tribulation" => {
            ops_npc_trib::op_trigger_tribulation(host, args).map(GodOpOutcome::Applied)
        }
        other => Err(("unknown_god_op", format!("Unknown NPC op '{other}'."))),
    }
}

pub(super) fn refresh_person_power(host: &mut SimHost, pid: sim_core::PersonId, gd: &GameData) {
    let cache = std::sync::Arc::clone(&host.graph_cache);
    if let Some(g) = cache.dao_graph() {
        let _ = sim_world::build_gen::generator::refresh_power_with_graph(&mut host.db, pid, g, gd);
    } else {
        let _ = sim_world::build_gen::generator::refresh_power(&mut host.db, pid, gd);
    }
}

fn op_grant_stones(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let amt = args.amount.unwrap_or(500.0);
    if !amt.is_finite() || amt <= 0.0 || amt > MAX_STONES_OP {
        return Err(("invalid_amount", format!("Invalid stone amount {amt}.")));
    }
    let holder = holder_of(host, pid);
    let minted = host
        .db
        .ledger
        .mint(&holder, amt, &MoneyCause::Custom("god_mode".to_owned()))
        .map_err(|e| ("ledger_error", e.to_string()))?;
    mark_person_divine_touched(host, pid);
    let p_name = display::person_label(&host.db, pid);
    log_divine_event(
        host,
        "divine_grant_stones",
        vec![pid.to_string()],
        format!("Divine decree granted {minted:.0} spirit stones to {p_name}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("Granted {minted:.0} spirit stones to {p_name}."))
}

fn op_drain_stones(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<GodOpOutcome, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let req_amt = args.amount.unwrap_or(10.0);
    if !req_amt.is_finite() || req_amt <= 0.0 || req_amt > MAX_STONES_OP {
        return Err(("invalid_amount", format!("Invalid drain amount {req_amt}.")));
    }
    let holder = holder_of(host, pid);
    let bal = host.db.ledger.balance(&holder).max(0.0);
    let amt = req_amt.min(bal);
    let p_name = display::person_label(&host.db, pid);
    if amt <= 0.0 {
        return Ok(GodOpOutcome::NoOp(format!(
            "{p_name} already has 0 spirit stones (no change)."
        )));
    }
    let burned = host
        .db
        .ledger
        .burn(&holder, amt, &MoneyCause::Custom("god_mode".to_owned()))
        .map_err(|e| ("ledger_error", e.to_string()))?;
    mark_person_divine_touched(host, pid);
    log_divine_event(
        host,
        "divine_drain_stones",
        vec![pid.to_string()],
        format!("Divine decree drained {burned:.0} spirit stones from {p_name}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(GodOpOutcome::Applied(format!(
        "Drained {burned:.0} spirit stones from {p_name}."
    )))
}

fn op_spawn_item(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let template = args.text.map(str::trim).unwrap_or("");
    if template.is_empty() {
        return Err((
            "missing_template",
            "spawn_item requires template_id.".to_owned(),
        ));
    }
    let qty_raw = args.amount.unwrap_or(1.0);
    if !qty_raw.is_finite() {
        return Err(("invalid_amount", "qty must be finite.".to_owned()));
    }
    // RC16-5B-15: truncate to integer quantity and clamp non-stackable items to 1.
    let qty = qty_raw.floor().clamp(1.0, 99.0);
    let Some(gd) = host.game_data.clone() else {
        return Err((
            "unknown_template",
            format!("Unknown item template '{template}'."),
        ));
    };
    let named_def = gd.named_items.get_by_key(template).cloned();
    if let Some(ref nd) = named_def {
        if nd.npc_allowed == Some(false) && host.db.ledger.player_id() != Some(pid) {
            return Err((
                "npc_item_forbidden",
                format!("Item '{template}' cannot be granted to an NPC."),
            ));
        }
        if is_unique_named(&gd, nd)
            && !is_named_item_available(&gd, &host.db, nd, i64::from(host.year))
        {
            return Err((
                "unique_item_exists",
                format!("Unique item '{template}' already exists."),
            ));
        }
    }
    let p_realm = host
        .db
        .people
        .get(pid)
        .map_or(0, |p| p.realm_index.clamp(0, 4));
    let raw_iid = host.db.alloc_id("items");
    let Some(iid) = ItemId::from_u32(raw_iid) else {
        return Err(("alloc_failed", "Item ID allocation failed.".to_owned()));
    };
    let mut rec: ItemRecord = if let Some(ref n) = named_def {
        let mut r = build_named_item_record(
            &gd,
            iid,
            n,
            p_realm,
            Some(pid.to_string()),
            false,
            sim_core::OrdMap::new(),
        );
        if !is_unique_named(&gd, n) {
            r.qty = Some(qty);
        }
        r
    } else if let Some(hydrated) =
        ops_npc_trib::build_spawned_catalog_item(&gd, iid, template, pid.to_string(), qty, p_realm)
    {
        hydrated
    } else {
        return Err((
            "unknown_template",
            format!("Unknown item template '{template}'."),
        ));
    };
    if matches!(
        rec.kind.as_deref(),
        Some("artifact" | "cong_phap" | "diagram_manual" | "egg" | "storage")
    ) {
        rec.qty = Some(1.0);
    }
    let eff_qty = rec.qty.unwrap_or(1.0);
    let item_name = rec
        .name
        .clone()
        .unwrap_or_else(|| display::template_item_label(Some(&gd), template));
    let p_name = display::person_label(&host.db, pid);
    host.db.upsert_item(iid, rec);
    mark_item_divine_touched(host, iid);
    mark_person_divine_touched(host, pid);
    log_divine_event(
        host,
        "divine_spawn_item",
        vec![pid.to_string()],
        format!("Divine decree manifested {eff_qty:.0}x {item_name} for {p_name}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!(
        "Manifested {eff_qty:.0}x {item_name} for {p_name}."
    ))
}

fn op_transfer_artifact(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let raw_item = args.secondary_id.or(args.text).map(str::trim).unwrap_or("");
    let Some(iid) = parse_prefixed_id::<ItemId>("i", raw_item) else {
        return Err(("unknown_item", format!("Unknown item '{raw_item}'.")));
    };
    let pid_s = pid.to_string();
    let iid_s = iid.to_string();
    let is_player_target = host.db.ledger.player_id() == Some(pid);
    let (old_owner, template_key) = match host.db.items.get(iid) {
        Some(it) => {
            if it
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null())
            {
                return Err((
                    "item_destroyed",
                    format!("Item '{raw_item}' has been destroyed."),
                ));
            }
            if it.lost == Some(true) {
                return Err(("item_lost", format!("Item '{raw_item}' is lost.")));
            }
            if it.consigned == Some(true) || it.reserved == Some(true) {
                return Err((
                    "item_locked",
                    format!("Item '{raw_item}' is consigned or reserved."),
                ));
            }
            if it.owner_id.as_deref() == Some(pid_s.as_str()) {
                return Err(("already_owned", format!("{pid} already owns {raw_item}.")));
            }
            let tpl = it
                .template_id
                .clone()
                .filter(|s| !s.is_empty())
                .or_else(|| {
                    it.template
                        .as_ref()
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                })
                .or_else(|| {
                    it.extras
                        .get("named_id")
                        .and_then(Value::as_str)
                        .map(str::to_owned)
                })
                .unwrap_or_default();
            (it.owner_id.clone(), tpl)
        }
        None => return Err(("unknown_item", format!("Unknown item '{raw_item}'."))),
    };
    if !is_player_target
        && !template_key.is_empty()
        && host
            .game_data
            .as_deref()
            .and_then(|gd| gd.named_items.get_by_key(&template_key))
            .is_some_and(|nd| nd.npc_allowed == Some(false))
    {
        return Err((
            "npc_item_forbidden",
            format!("Item '{raw_item}' cannot be transferred to an NPC."),
        ));
    }
    if let Some(ref old_s) = old_owner
        && let Ok(old_pid) = old_s.parse::<sim_core::PersonId>()
        && host.db.people.get(old_pid).is_some_and(|op| {
            op.sealing_job.as_ref().is_some_and(|sj| {
                sj.get("item_id").and_then(Value::as_str) == Some(iid_s.as_str())
                    || sj.get("blank_item_id").and_then(Value::as_str) == Some(iid_s.as_str())
            })
        })
    {
        return Err((
            "item_locked",
            format!("Item '{raw_item}' is locked in an active sealing job."),
        ));
    }
    let mut old_pid_opt = None;
    if let Some(old_s) = old_owner
        && let Ok(old_pid) = old_s.parse::<sim_core::PersonId>()
        && let Some(op) = host.db.people.get_mut(old_pid)
    {
        old_pid_opt = Some(old_pid);
        match op.equipped.as_mut() {
            Some(Value::Array(arr)) => {
                arr.retain(|v| v.as_str() != Some(iid_s.as_str()));
            }
            Some(Value::Object(eq)) => {
                eq.retain(|_, v| v.as_str() != Some(iid_s.as_str()));
            }
            _ => {}
        }
        if let Some(slots) = op.equip_slots.as_mut() {
            slots.shift_remove(&iid_s);
        }
        // RC14-5B-23: clear ALL 5 natal bond fields (`build_generator.gd:3448`).
        if op.natal_item_id.as_deref() == Some(iid_s.as_str()) {
            op.natal_item_id = None;
            op.natal_seasons = None;
            op.natal_base_seasons = None;
            op.natal_anchor_season = None;
            op.natal_paused = None;
        }
        // Strip talisman pouch (`RC14-5B-23`) and talisman/fight-prep slots (`RC5B-P1-16`).
        if let Some(Value::Array(pouch)) = op.talisman_pouch.as_mut() {
            pouch.retain(|v| {
                v.as_str() != Some(iid_s.as_str())
                    && v.get("item_id").and_then(Value::as_str) != Some(iid_s.as_str())
                    && v.get("id").and_then(Value::as_str) != Some(iid_s.as_str())
            });
        }
        if let Some(Value::Array(ts)) = op.slotted_talismans.as_mut() {
            for slot in ts.iter_mut() {
                let matches = slot.as_str() == Some(iid_s.as_str())
                    || slot.get("item_id").and_then(Value::as_str) == Some(iid_s.as_str());
                if matches {
                    *slot = Value::Null;
                }
            }
        }
        if let Some(pb) = op.slotted_phu_bao.as_ref()
            && (pb.as_str() == Some(iid_s.as_str())
                || pb.get("item_id").and_then(Value::as_str) == Some(iid_s.as_str()))
        {
            op.slotted_phu_bao = None;
        }
        for diag in [
            op.diagram.as_mut(),
            op.diagram_preset_foreseen.as_mut(),
            op.diagram_preset_ambush.as_mut(),
        ]
        .into_iter()
        .flatten()
        {
            if diag.offense_talisman.as_deref() == Some(iid_s.as_str()) {
                diag.offense_talisman = None;
            }
            if diag.defense_talisman.as_deref() == Some(iid_s.as_str()) {
                diag.defense_talisman = None;
            }
        }
        for key in ["offense_prep", "defense_prep"] {
            if op.extras.get(key).and_then(Value::as_str) == Some(iid_s.as_str()) {
                op.extras.shift_remove(key);
            }
        }
    }
    if let Some(it) = host.db.items.get_mut(iid) {
        it.lost = Some(false);
        it.bound = Some(false);
        it.plot = None;
        it.extras.shift_remove("place_id");
    }
    host.db
        .set_item_owner(iid, Some(pid_s))
        .map_err(|e| ("transfer_failed", e.to_string()))?;
    if let Some(old_pid) = old_pid_opt {
        sim_world::economy::outbound::refund_departed_item_tree(&mut host.db, old_pid, iid);
    }
    mark_item_divine_touched(host, iid);
    mark_person_divine_touched(host, pid);
    if let Some(gd) = host.game_data.clone() {
        if let Some(old_pid) = old_pid_opt {
            refresh_person_power(host, old_pid, &gd);
        }
        refresh_person_power(host, pid, &gd);
    }
    if let Some(old_pid) = old_pid_opt {
        host.db.mark_hook_dirty(old_pid);
    }
    host.db.mark_hook_dirty(pid);
    let p_name = display::person_label(&host.db, pid);
    let it_name = display::item_label(&host.db, host.game_data.as_deref(), iid);
    log_divine_event(
        host,
        "divine_transfer_artifact",
        vec![pid.to_string()],
        format!("Divine decree transferred {it_name} to {p_name}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("Transferred {it_name} to {p_name}."))
}

fn parse_god_stage(text: Option<&str>) -> Option<i64> {
    let raw = text?.trim();
    if raw.is_empty() {
        return None;
    }
    if let Ok(n) = raw.parse::<i64>() {
        return Some(n.clamp(0, 3));
    }
    match raw.to_ascii_lowercase().as_str() {
        "early" | "so_ky" | "sơ kỳ" | "initial" => Some(0),
        "mid" | "middle" | "trung_ky" | "trung kỳ" => Some(1),
        "late" | "hau_ky" | "hậu kỳ" => Some(2),
        "peak" | "vien_man" | "viên mãn" | "dinh_phong" => Some(3),
        _ => None,
    }
}

fn op_advance_realm(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<GodOpOutcome, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let max_realm = host
        .game_data
        .as_deref()
        .map_or(4_i64, |gd| gd.realms.len().saturating_sub(1) as i64);
    let (cur_realm, cur_stage) = host
        .db
        .people
        .get(pid)
        .map_or((0, 0), |p| (p.realm_index, p.stage));
    let target_realm = args.amount.map_or((cur_realm + 1).min(max_realm), |r| {
        (r.floor() as i64).clamp(0, max_realm)
    });
    let parsed_stage = parse_god_stage(args.text);
    let target_stage = parsed_stage.unwrap_or(0);
    let p_name = display::person_label(&host.db, pid);
    let cur_realm_lbl = display::realm_label(host.game_data.as_deref(), cur_realm);
    let tgt_realm_lbl = display::realm_label(host.game_data.as_deref(), target_realm);
    if target_realm < cur_realm && args.flag != Some(true) {
        return Err((
            "realm_downgrade_not_allowed",
            format!(
                "Cannot downgrade {p_name} from {cur_realm_lbl} to {tgt_realm_lbl} without allow downgrade enabled."
            ),
        ));
    }
    if target_realm == cur_realm && (parsed_stage.is_none() || target_stage == cur_stage) {
        return Ok(GodOpOutcome::NoOp(format!(
            "{p_name} is already at {cur_realm_lbl} (no change)."
        )));
    }
    let first_lvl = host
        .game_data
        .as_deref()
        .map_or(target_realm * 3 + 1 + target_stage, |gd| {
            stage_first_level(gd, target_realm, target_stage)
        });
    let gd_arc = host.game_data.clone();
    let is_demotion =
        target_realm < cur_realm || (target_realm == cur_realm && target_stage < cur_stage);
    let is_promotion =
        target_realm > cur_realm || (target_realm == cur_realm && target_stage > cur_stage);
    if let Some(p) = host.db.people.get_mut(pid) {
        if is_promotion || is_demotion {
            let old_lv = p.level;
            let new_lv = if is_demotion {
                first_lvl
            } else {
                first_lvl.max(p.level)
            };
            let delta_pts = if is_demotion {
                0
            } else if let Some(gd) = gd_arc.as_deref() {
                points_total(gd, new_lv).saturating_sub(points_total(gd, old_lv))
            } else {
                (target_realm - cur_realm).max(0) * 2
            };
            p.realm_index = target_realm;
            p.stage = target_stage;
            p.level = new_lv;
            p.level_peak = p.level_peak.max(p.level);
            p.tu_vi = 0.0;
            p.tree_points = Some(p.tree_points.unwrap_or(0) + delta_pts);
            if target_realm > cur_realm {
                p.sun_dao_tam_realm_gained = None;
                p.bt_fate = None;
                p.extras.shift_remove("bt_fate");
            }
        }
        if target_realm >= 4 {
            p.has_ledger_or_biography_milestone = Some(true);
        }
        // Seed a starter `cong_phap` if empty (`god_mode_ops.gd:1723-1776`, `RC5B-P1-16`).
        if p.techniques.is_empty()
            && let Some(gd) = gd_arc.as_deref()
            && let Some((_, _, tpl)) = gd
                .items_cong_phap
                .templates
                .iter()
                .find(|(_, _, t)| t.tech_kind == "main" && i64::from(t.tier) <= target_realm)
                .or_else(|| gd.items_cong_phap.templates.iter().next())
        {
            let tid = tpl.id.clone();
            let def = Arc::new(build_tech_def_from_template(gd, tpl, false));
            if p.main_tech.as_deref().is_none_or(str::is_empty) {
                p.main_tech = Some(tid.clone());
            }
            p.techniques.insert(
                tid.clone(),
                sim_data::records_entities::PersonTechRecord {
                    id: Some(tid),
                    level: Some(1),
                    layer: Some(1),
                    mastery: Some(0.0),
                    seal_seasons: Some(0),
                    source: Some("god_mode".to_owned()),
                    def: Some(def),
                    ..sim_data::records_entities::PersonTechRecord::default()
                },
            );
        }
    }
    mark_person_divine_touched(host, pid);
    if let Some(gd) = gd_arc.as_deref() {
        let cache = std::sync::Arc::clone(&host.graph_cache);
        let s_abs = abs_season(host);
        if is_promotion && let Some(g) = cache.dao_graph() {
            if let Some(bc) = cache.build_gen() {
                let _ = sim_world::build_gen::generator::on_breakthrough_cached(
                    &mut host.db,
                    pid,
                    g,
                    gd,
                    bc,
                    host.seed,
                    s_abs,
                );
            } else {
                let _ = sim_world::build_gen::generator::on_breakthrough(
                    &mut host.db,
                    pid,
                    g,
                    gd,
                    host.seed,
                    s_abs,
                );
            }
        }
        refresh_person_power(host, pid, gd);
    }
    host.db.mark_hook_dirty_with_pinned(pid);
    log_divine_event(
        host,
        "divine_advance_realm",
        vec![pid.to_string()],
        format!("Divine decree elevated {p_name} to {tgt_realm_lbl}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(GodOpOutcome::Applied(format!(
        "Elevated {p_name} to {tgt_realm_lbl}."
    )))
}

fn op_grant_technique(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<GodOpOutcome, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let tech_id = args.text.map(str::trim).unwrap_or("");
    if tech_id.is_empty() {
        return Err((
            "missing_technique_id",
            "grant_technique requires technique_id.".to_owned(),
        ));
    }
    let Some(gd) = host.game_data.clone() else {
        return Err((
            "unknown_technique",
            format!("Unknown cong_phap technique '{tech_id}'."),
        ));
    };
    let Some(def) = gd
        .items_cong_phap
        .templates
        .get_by_key(tech_id)
        .map(|tpl| Arc::new(build_tech_def_from_template(&gd, tpl, false)))
    else {
        return Err((
            "unknown_technique",
            format!("Unknown cong_phap technique '{tech_id}'."),
        ));
    };
    let p_name = display::person_label(&host.db, pid);
    let tech_name = display::technique_label(Some(&gd), tech_id);
    // RC14-5B-14 & RC16-5B-11: no-op if already owned (never wipe mastered level or evict checkpoint).
    if host
        .db
        .people
        .get(pid)
        .is_some_and(|p| p.techniques.contains_key(tech_id))
    {
        return Ok(GodOpOutcome::NoOp(format!(
            "{p_name} already knows {tech_name} (no change)."
        )));
    }
    if let Some(p) = host.db.people.get_mut(pid) {
        if p.main_tech.as_deref().is_none_or(str::is_empty) {
            p.main_tech = Some(tech_id.to_owned());
        }
        p.techniques.insert(
            tech_id.to_owned(),
            sim_data::records_entities::PersonTechRecord {
                id: Some(tech_id.to_owned()),
                level: Some(1),
                layer: Some(1),
                mastery: Some(0.0),
                seal_seasons: Some(0),
                source: Some("god_mode".to_owned()),
                def: Some(def),
                ..sim_data::records_entities::PersonTechRecord::default()
            },
        );
    }
    mark_person_divine_touched(host, pid);
    refresh_person_power(host, pid, &gd);
    host.db.mark_hook_dirty(pid);
    log_divine_event(
        host,
        "divine_grant_technique",
        vec![pid.to_string()],
        format!("Divine decree bestowed {tech_name} upon {p_name}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(GodOpOutcome::Applied(format!(
        "Bestowed {tech_name} upon {p_name}."
    )))
}
