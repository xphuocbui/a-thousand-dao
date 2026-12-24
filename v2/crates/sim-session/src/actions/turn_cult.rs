//! Character loadout, item consumption, technique slotting, cultivation & breakthrough handlers.

#[path = "turn_cult_items.rs"]
mod turn_cult_items;
#[path = "turn_cult_treasures.rs"]
mod turn_cult_treasures;
#[path = "turn_cult_trib.rs"]
mod turn_cult_trib;

use serde_json::{Value, json};
use sim_api::Reply;
use sim_combat::tribulation_rules::{is_tribulation_enabled, step_for_realm};
use sim_data::{DataVal, ItemRecord};
use sim_rules::character::linh_can::LinhCan;
use sim_rules::cultivation::cong_phap;
use sim_rules::cultivation::ladder::{at_bottleneck, points_total, stage_first_level};
use sim_rules::cultivation::rules::breakthrough_chance;
use sim_rules::items::{EquipConfig, can_equip_in_slot};

use self::turn_cult_items::{apply_real_pill_effect, build_player_sheet};
use self::turn_cult_treasures::apply_real_treasure_effect;
use self::turn_cult_trib::{
    attempt_ascension_inner, build_tech_def_from_template, check_realm_condition,
    choose_tribulation_reward_inner, consume_one_item, find_pha_canh_talisman,
    run_tribulation_step,
};
use crate::actions::{ActionCtx, ack, err, parse_item_id};
use crate::views::resolve_person_id;

pub fn equip_item(item_id: &str, slot: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("not_owned", format!("You own no pháp bảo {item_id}."));
    };
    let p_str = pid.to_string();
    let Some(it) = ctx
        .db
        .items
        .get(iid)
        .filter(|it| {
            it.owner_id.as_deref() == Some(p_str.as_str())
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
        })
        .cloned()
    else {
        return err("not_owned", format!("You own no pháp bảo {item_id}."));
    };
    if it.kind.as_deref() != Some("artifact") {
        return err("not_equippable", format!("You own no pháp bảo {item_id}."));
    }
    let eq_cfg = ctx.game_data.map(EquipConfig::from_game_data);
    let requested = slot.map(str::trim).filter(|s| !s.is_empty());
    let target_slot = if let Some(s) = requested {
        if let Some(cfg) = eq_cfg.as_ref()
            && !can_equip_in_slot(&it, s, cfg)
        {
            return err(
                "invalid_slot",
                format!("Item {item_id} cannot be equipped in slot '{s}'."),
            );
        }
        s.to_owned()
    } else if let Some(cfg) = eq_cfg.as_ref() {
        cfg.base_slots
            .iter()
            .find(|(s, _)| can_equip_in_slot(&it, s, cfg))
            .map_or_else(|| "extra".to_owned(), |(s, _)| s.clone())
    } else {
        it.extras
            .get("slot")
            .and_then(Value::as_str)
            .unwrap_or("extra")
            .to_owned()
    };
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let eq = person.equipped.get_or_insert_with(|| json!({}));
    if let Some(map) = eq.as_object_mut() {
        let id_str = iid.to_string();
        map.retain(|_, v| v.as_str() != Some(id_str.as_str()));
        map.insert(target_slot.clone(), Value::String(id_str));
    }
    ack("equip_item", format!("equipped {item_id} in {target_slot}"))
}

pub fn unequip_item(slot_or_item: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let Some(map) = person.equipped.as_mut().and_then(Value::as_object_mut) else {
        return err("not_equipped", format!("{slot_or_item} is not equipped."));
    };
    if map.remove(slot_or_item).is_some() {
        return ack("unequip_item", format!("unequipped slot {slot_or_item}"));
    }
    let found_key = map
        .iter()
        .find_map(|(k, v)| (v.as_str() == Some(slot_or_item)).then(|| k.clone()));
    if let Some(k) = found_key {
        map.remove(&k);
        return ack(
            "unequip_item",
            format!("unequipped {slot_or_item} from {k}"),
        );
    }
    err("not_equipped", format!("{slot_or_item} is not equipped."))
}

pub fn use_item(item_id: &str, target_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("not_owned", format!("You have no pill {item_id}."));
    };
    let p_str = pid.to_string();
    let Some(item) = ctx
        .db
        .items
        .get(iid)
        .filter(|it| it.owner_id.as_deref() == Some(p_str.as_str()))
        .cloned()
    else {
        return err("not_owned", format!("You have no pill {item_id}."));
    };
    if item
        .extras
        .get("destroyed_year")
        .is_some_and(|v| !v.is_null())
        || item.reserved.unwrap_or(false)
        || item.consigned.unwrap_or(false)
    {
        return err(
            "unavailable",
            format!("{item_id} is currently unavailable."),
        );
    }
    let kind = item.kind.as_deref().unwrap_or("");
    let tpl_id = item
        .template_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| item.template.as_ref().and_then(Value::as_str))
        .unwrap_or("")
        .to_owned();

    let msg = match kind {
        "pill" => {
            let Some(gd) = ctx.game_data else {
                return err("game_data_not_loaded", "pill effects require GameData");
            };
            match apply_real_pill_effect(pid, &item, &tpl_id, gd, ctx) {
                Ok(m) => m,
                Err((code, msg)) => return err(code, msg),
            }
        }
        "treasure" => {
            let Some(gd) = ctx.game_data else {
                return err("game_data_not_loaded", "treasure effects require GameData");
            };
            match apply_real_treasure_effect(pid, &item, &tpl_id, target_id, gd, ctx) {
                Ok(m) => m,
                Err((code, msg)) => return err(code, msg),
            }
        }
        _ => {
            return err(
                "not_usable",
                format!("Item {item_id} cannot be consumed directly."),
            );
        }
    };

    let qty = item.qty.unwrap_or(1.0);
    if qty <= 1.0 {
        let _ = ctx.db.remove_item(iid);
    } else if let Some(it) = ctx.db.items.get_mut(iid) {
        it.qty = Some(qty - 1.0);
    }
    ack("use_item", msg)
}

pub fn discard_bound_artifact(item_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("not_owned", "item is not owned");
    };
    let p_str = pid.to_string();
    let owned = ctx
        .db
        .items
        .get(iid)
        .is_some_and(|it| it.owner_id.as_deref() == Some(p_str.as_str()));
    if !owned {
        return err("not_owned", "item is not owned");
    }
    let is_natal = ctx
        .db
        .people
        .get(pid)
        .is_some_and(|p| p.natal_item_id.as_deref() == Some(item_id));
    if !is_natal {
        return err(
            "not_bound",
            "Only your natal bound artifact can be discarded here.",
        );
    }
    let _ = ctx.db.remove_item(iid);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.natal_item_id = None;
        if let Some(map) = p.equipped.as_mut().and_then(Value::as_object_mut) {
            map.retain(|_, v| v.as_str() != Some(item_id));
        }
    }
    ack("discard_bound_artifact", format!("discarded {item_id}"))
}

pub fn learn_manual(item_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("not_owned", format!("You own no manual {item_id}."));
    };
    let p_str = pid.to_string();
    let Some(it) = ctx
        .db
        .items
        .get(iid)
        .filter(|it| {
            it.owner_id.as_deref() == Some(p_str.as_str())
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
        })
        .cloned()
    else {
        return err("not_owned", format!("You own no manual {item_id}."));
    };
    let explicit_tech = it.tech_id.as_deref().filter(|s| !s.is_empty()).or_else(|| {
        it.extras
            .get("tech_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
    });
    let resolved_id = match it.kind.as_deref() {
        Some("diagram" | "diagram_manual") => it
            .diagram_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| {
                it.extras
                    .get("diagram_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            })
            .or(explicit_tech)
            .or(it.template_id.as_deref()),
        _ => explicit_tech.or(it.template_id.as_deref()),
    }
    .unwrap_or("")
    .to_owned();
    let learnable = match it.kind.as_deref() {
        None => explicit_tech.is_some(),
        Some(
            "manual" | "cong_phap" | "diagram" | "diagram_manual" | "blueprint"
            | "artifact_blueprint" | "pattern" | "talisman_pattern",
        ) => true,
        Some(_) => false,
    };
    if !learnable {
        return err("not_manual", format!("Item {item_id} is not a manual."));
    }
    let gd_opt = ctx.game_data;
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    match it.kind.as_deref() {
        Some("diagram" | "diagram_manual") if !resolved_id.is_empty() => {
            if p.known_diagrams
                .iter()
                .any(|v| v.as_str() == Some(resolved_id.as_str()))
            {
                return err(
                    "already_known",
                    format!("You already know diagram '{resolved_id}'."),
                );
            }
            p.known_diagrams.push(Value::String(resolved_id.clone()));
        }
        Some("blueprint" | "artifact_blueprint") if !resolved_id.is_empty() => {
            if p.known_blueprints
                .iter()
                .any(|v| v.as_str() == Some(resolved_id.as_str()))
            {
                return err(
                    "already_known",
                    format!("You already know blueprint '{resolved_id}'."),
                );
            }
            p.known_blueprints.push(Value::String(resolved_id.clone()));
        }
        Some("pattern" | "talisman_pattern") if !resolved_id.is_empty() => {
            if p.known_talisman_patterns
                .iter()
                .any(|v| v.as_str() == Some(resolved_id.as_str()))
            {
                return err(
                    "already_known",
                    format!("You already know pattern '{resolved_id}'."),
                );
            }
            p.known_talisman_patterns
                .push(Value::String(resolved_id.clone()));
        }
        _ => {
            let key = if resolved_id.is_empty() {
                item_id.to_owned()
            } else {
                resolved_id.clone()
            };
            if p.techniques.contains_key(&key) {
                return err(
                    "already_known",
                    format!("You already know technique '{key}'."),
                );
            }
            let adapted = it
                .extras
                .get("adapted_copy")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let def = gd_opt
                .and_then(|gd| gd.items_cong_phap.templates.get_by_key(&key))
                .map(|tpl| build_tech_def_from_template(tpl, adapted));
            p.techniques.insert(
                key.clone(),
                sim_data::records_entities::PersonTechRecord {
                    id: Some(key),
                    level: Some(1),
                    layer: Some(1),
                    source: Some("manual".to_owned()),
                    adapted_copy: Some(adapted),
                    def: def.map(std::sync::Arc::new),
                    ..sim_data::records_entities::PersonTechRecord::default()
                },
            );
        }
    }
    ack("learn_manual", format!("learned {resolved_id}"))
}

pub fn set_cong_phap_slot(slot: &str, tech_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let lc = LinhCan::from_person(&person);
    if let Some(tid) = tech_id {
        let Some(tview) = cong_phap::technique_entry(&person, tid) else {
            return err("unknown_technique", "You do not know that technique.");
        };
        if !cong_phap::usable(&lc, &tview) {
            return err(
                "unusable_technique",
                "Your spiritual root does not match this technique.",
            );
        }
        if slot == "second" {
            let cap_req = ctx
                .game_data
                .and_then(|gd| gd.items_cong_phap.config.get("second_main_capability"))
                .and_then(DataVal::as_i64)
                .unwrap_or(6) as u32;
            if !sim_rules::dao::person_capabilities(&person).contains(&cap_req) {
                return err(
                    "missing_capability",
                    "Second main technique requires capability #6.",
                );
            }
            if person.main_tech.as_deref() == Some(tid) || person.aux_tech.iter().any(|x| x == tid)
            {
                return err("duplicate_technique", "Technique is already slotted.");
            }
        } else if slot == "main" {
            if person.second_tech.as_deref() == Some(tid)
                || person.aux_tech.iter().any(|x| x == tid)
            {
                return err("duplicate_technique", "Technique is already slotted.");
            }
        } else {
            let aux_cap = ctx
                .game_data
                .and_then(|gd| gd.items_cong_phap.config.get("aux_slots"))
                .and_then(DataVal::as_i64)
                .unwrap_or(2) as usize;
            if person.main_tech.as_deref() == Some(tid)
                || person.second_tech.as_deref() == Some(tid)
                || person.aux_tech.iter().any(|x| x == tid)
            {
                return err("duplicate_technique", "Technique is already slotted.");
            }
            if person.aux_tech.len() >= aux_cap {
                return err(
                    "aux_slots_full",
                    format!("Maximum {aux_cap} auxiliary techniques."),
                );
            }
        }
    }
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    match slot {
        "main" => p.main_tech = tech_id.map(str::to_owned),
        "second" => p.second_tech = tech_id.map(str::to_owned),
        _ => match tech_id {
            Some(tid) => p.aux_tech.push(tid.to_owned()),
            None => p.aux_tech.clear(),
        },
    }
    ack("set_cong_phap_slot", format!("{slot} updated"))
}

pub fn attempt_breakthrough(
    pill_item_id: Option<&str>,
    use_talisman: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    if !ctx.session.pending_event.is_null() {
        return err("event_waiting", "event_waiting");
    }
    let Some(gd) = ctx.game_data else {
        return err("game_data_not_loaded", "breakthrough requires GameData");
    };
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    if !at_bottleneck(&person, gd) {
        return err(
            "not_at_bottleneck",
            format!(
                "You are not at a bottleneck (realm {}, stage {}).",
                person.realm_index, person.stage
            ),
        );
    }
    if let Err(msg) = check_realm_condition(&person, gd) {
        return err("condition_unmet", msg);
    }

    let mut pill_rank = -1_i64;
    let mut pill_to_consume: Option<sim_core::ItemId> = None;
    if let Some(pi) = pill_item_id {
        let Some(iid) = parse_item_id(pi) else {
            return err("pill_not_owned", format!("pill '{pi}' is not owned"));
        };
        let p_str = pid.to_string();
        let Some(pill_it) = ctx
            .db
            .items
            .get(iid)
            .filter(|it| {
                it.owner_id.as_deref() == Some(p_str.as_str())
                    && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                    && !it.reserved.unwrap_or(false)
                    && !it.consigned.unwrap_or(false)
            })
            .cloned()
        else {
            return err(
                "pill_not_owned",
                format!("pill '{pi}' is not owned or unavailable"),
            );
        };
        if pill_it.kind.as_deref() != Some("pill") {
            return err("invalid_pill", format!("{pi} is not a breakthrough pill."));
        }
        let p_tpl = pill_it
            .template_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| pill_it.template.as_ref().and_then(Value::as_str))
            .unwrap_or("");
        let req_tag = gd
            .realms
            .iter()
            .nth((person.realm_index + 1).max(0) as usize)
            .and_then(|(_, _, r)| r.entry_requirement.as_ref())
            .and_then(|er| er.get("item_tag"))
            .and_then(DataVal::as_str);
        if let Some(tag) = req_tag
            && p_tpl != tag
        {
            return err(
                "wrong_pill",
                format!("Breakthrough requires {tag}, not {p_tpl}."),
            );
        }
        let Some(rec) = gd.items_recipes.recipes.get_by_key(p_tpl) else {
            return err("invalid_pill", format!("Unknown pill recipe '{p_tpl}'."));
        };
        if rec.effect.get("type").and_then(DataVal::as_str) != Some("breakthrough") {
            return err(
                "invalid_pill",
                format!("{} is not a breakthrough pill.", rec.name),
            );
        }
        pill_rank = pill_it
            .quality
            .as_ref()
            .and_then(Value::as_i64)
            .unwrap_or(0)
            .max(0);
        pill_to_consume = Some(iid);
    } else {
        let bare_used = person
            .extras
            .get("bare_attempts")
            .and_then(Value::as_i64)
            .unwrap_or(0);
        let bare_cap = gd
            .cultivation_realms_meta
            .sections
            .get("breakthrough")
            .and_then(|b| b.get("bare_attempt_cap"))
            .and_then(DataVal::as_i64)
            .unwrap_or(3);
        if bare_used >= bare_cap {
            return err(
                "bare_cap_reached",
                format!("Bare breakthrough attempt limit ({bare_cap}) reached."),
            );
        }
    }

    let mut talisman_to_consume: Option<sim_core::ItemId> = None;
    let apply_talisman = if use_talisman {
        if pill_rank < 0 {
            return err(
                "talisman_requires_pill",
                "Phá Cảnh Phù can only be used on a pill attempt.",
            );
        }
        let tal_key = format!("breakthrough_talisman_used:{}", person.realm_index);
        if person.extras.get(&tal_key).and_then(Value::as_bool) == Some(true) {
            return err(
                "talisman_already_used",
                "Phá Cảnh Phù already used for this realm step.",
            );
        }
        let Some(tid) = find_pha_canh_talisman(pid, ctx) else {
            return err("no_talisman", "You own no available Phá Cảnh Phù.");
        };
        talisman_to_consume = Some(tid);
        true
    } else {
        false
    };

    let owned_items: Vec<ItemRecord> = ctx
        .db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&id| ctx.db.items.get(id))
        .filter(|it| it.extras.get("destroyed_year").is_none_or(Value::is_null))
        .cloned()
        .collect();
    let sheet = build_player_sheet(&person, gd, &owned_items, ctx);
    let chance = breakthrough_chance(&person, gd, &sheet, pill_rank, apply_talisman, 0.0)
        .total
        .clamp(0.0, 1.0);

    // Consume pill & talisman only after every check passed.
    if let Some(iid) = pill_to_consume {
        consume_one_item(ctx, iid);
    }
    if let Some(tid) = talisman_to_consume {
        consume_one_item(ctx, tid);
        if let Some(p) = ctx.db.people.get_mut(pid) {
            p.extras.insert(
                format!("breakthrough_talisman_used:{}", person.realm_index),
                Value::Bool(true),
            );
        }
    }

    let roll = f64::from(ctx.rng.randf());
    if roll < chance {
        let advancing_realm = sim_rules::cultivation::ladder::at_great_perfection(&person, gd);
        let next_realm = if advancing_realm {
            (person.realm_index + 1).min(4)
        } else {
            person.realm_index
        };
        let wrapped_stage = if advancing_realm { 0 } else { person.stage + 1 };
        let next_lvl = stage_first_level(gd, next_realm, wrapped_stage);

        if advancing_realm
            && ctx.session.tribulation_enabled
            && is_tribulation_enabled(gd)
            && let Some(step) = step_for_realm(gd, person.realm_index)
        {
            match run_tribulation_step(pid, &person, &step, gd, ctx) {
                Ok(true) => {}
                Ok(false) => {
                    return ack(
                        "attempt_breakthrough",
                        format!(
                            "tribulation failed and claimed your life at '{}'",
                            step.name
                        ),
                    );
                }
                Err((code, msg)) => return err(code, msg),
            }
        }

        // Compute Dao Do points delta strictly BEFORE raising level_peak; never run NPC allocator on player.
        let prev_peak = person.level_peak;
        let new_peak = prev_peak.max(next_lvl.max(person.level));
        let pts_delta = (points_total(gd, new_peak) - points_total(gd, prev_peak)).max(0);
        if let Some(p) = ctx.db.people.get_mut(pid) {
            p.realm_index = next_realm;
            p.stage = wrapped_stage;
            p.level = next_lvl.max(p.level);
            p.level_peak = new_peak;
            p.tu_vi = 0.0;
            p.vitality = 1.0;
            p.failed_pills = 0;
            p.extras.shift_remove("bare_attempts");
            p.extras.shift_remove(&format!(
                "breakthrough_talisman_used:{}",
                person.realm_index
            ));
            p.tree_points = Some(p.tree_points.unwrap_or(0) + pts_delta);
        }
        ack(
            "attempt_breakthrough",
            format!("succeeded (chance={chance:.3}, roll={roll:.3}, +{pts_delta} pts)"),
        )
    } else {
        if let Some(p) = ctx.db.people.get_mut(pid) {
            p.tam_ma = (p.tam_ma + 8.0).clamp(0.0, 100.0);
            p.vitality = (p.vitality - 0.15).clamp(0.05, 1.0);
            p.tu_vi = (p.tu_vi * 0.85).max(0.0);
            if pill_rank >= 0 {
                p.failed_pills = p.failed_pills.saturating_add(1);
            } else {
                let prev = p
                    .extras
                    .get("bare_attempts")
                    .and_then(Value::as_i64)
                    .unwrap_or(0);
                p.extras.insert("bare_attempts".to_owned(), json!(prev + 1));
            }
        }
        ack(
            "attempt_breakthrough",
            format!("failed (chance={chance:.3}, roll={roll:.3})"),
        )
    }
}

/// Triggers the 4-wave Lv 110 Ascension tribulation (`hoa_than_to_ascension`).
pub fn attempt_ascension(ctx: &mut ActionCtx<'_>) -> Reply {
    attempt_ascension_inner(ctx)
}

pub fn meditate_heart_demon(ctx: &mut ActionCtx<'_>) -> Reply {
    if !ctx.session.pending_event.is_null() {
        return err("event_waiting", "event_waiting");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let used = p
        .heart_demon_used
        .as_ref()
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    if used >= 1.0 {
        return err(
            "already_meditated",
            "Heart demon already calmed this season.",
        );
    }
    let dao_tam = p.thien_phu.as_ref().map_or(45.0, |t| t.dao_tam);
    let drop = (6.0 + (dao_tam / 100.0) * 4.0).clamp(6.0, 10.0);
    let before = p.tam_ma;
    p.tam_ma = (before - drop).max(0.0);
    p.heart_demon_used = Some(json!(used + 1.0));
    ack(
        "meditate_heart_demon",
        format!("tam_ma {before:.1} -> {:.1}", p.tam_ma),
    )
}

pub fn choose_tribulation_reward(reward_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    choose_tribulation_reward_inner(reward_id, ctx)
}

pub fn set_retreat_wake_prefs(
    wake_on_event: bool,
    wake_on_season_cap: bool,
    max_seasons: u32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    ctx.session
        .retreat_wake_prefs
        .insert("wake_on_event".to_owned(), wake_on_event);
    ctx.session
        .retreat_wake_prefs
        .insert("wake_on_season_cap".to_owned(), wake_on_season_cap);
    ctx.session
        .knowledge
        .insert("retreat_max_seasons".to_owned(), json!(max_seasons));
    if let Some(pid) = resolve_person_id(None, ctx.session, ctx.db)
        && let Some(p) = ctx.db.people.get_mut(pid)
    {
        p.extras
            .insert("retreat_max_seasons".to_owned(), json!(max_seasons));
    }
    ack(
        "set_retreat_wake_prefs",
        format!("event={wake_on_event} cap={wake_on_season_cap} max={max_seasons}"),
    )
}
