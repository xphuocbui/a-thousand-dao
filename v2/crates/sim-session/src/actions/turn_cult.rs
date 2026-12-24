//! Character loadout, item consumption, technique slotting, cultivation & breakthrough handlers.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_rules::character::stat_sheet_phases::build as build_stat_sheet;
use sim_rules::cultivation::ladder::{at_bottleneck, stage_first_level};
use sim_rules::cultivation::rules::breakthrough_chance;
use sim_state::MoneyCause;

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
    let (owned, kind, default_slot) = match ctx.db.items.get(iid) {
        Some(it) if it.owner_id.as_deref() == Some(p_str.as_str()) => (
            true,
            it.kind.clone(),
            it.extras
                .get(&"slot".to_owned())
                .and_then(Value::as_str)
                .unwrap_or("weapon")
                .to_owned(),
        ),
        _ => (false, None, String::new()),
    };
    if !owned {
        return err("not_owned", format!("You own no pháp bảo {item_id}."));
    }
    // Mirror `game_session.gd::equip`: only actual artifacts (`kind == "artifact"`) may be equipped.
    if kind.as_deref() != Some("artifact") {
        return err("not_equippable", format!("You own no pháp bảo {item_id}."));
    }
    let target_slot = slot
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or(&default_slot)
        .to_owned();
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let eq = person.equipped.get_or_insert_with(|| json!({}));
    if let Some(map) = eq.as_object_mut() {
        map.insert(target_slot.clone(), Value::String(iid.to_string()));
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

pub fn use_item(item_id: &str, _target_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("not_owned", format!("You have no pill {item_id}."));
    };
    let p_str = pid.to_string();
    let (owned, kind, qty, dan_doc_add, vit_heal) = match ctx.db.items.get(iid) {
        Some(it) if it.owner_id.as_deref() == Some(p_str.as_str()) => (
            true,
            it.kind.clone().unwrap_or_default(),
            it.qty.unwrap_or(1.0),
            it.extras
                .get(&"dan_doc".to_owned())
                .and_then(Value::as_f64)
                .unwrap_or(2.0),
            it.extras
                .get(&"heal".to_owned())
                .and_then(Value::as_f64)
                .unwrap_or(0.15),
        ),
        _ => (false, String::new(), 0.0, 0.0, 0.0),
    };
    if !owned {
        return err("not_owned", format!("You have no pill {item_id}."));
    }
    if kind != "pill" && kind != "consumable" && kind != "talisman" {
        return err("not_usable", format!("Item {item_id} is not consumable."));
    }
    if qty <= 1.0 {
        let _ = ctx.db.remove_item(iid);
    } else if let Some(it) = ctx.db.items.get_mut(iid) {
        it.qty = Some(qty - 1.0);
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.vitality = (p.vitality + vit_heal).clamp(0.0, 1.0);
        p.dan_doc = (p.dan_doc + dan_doc_add).max(0.0);
        p.tu_vi = (p.tu_vi + 20.0).max(0.0);
    }
    ack("use_item", format!("used {item_id}"))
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
    let _ = ctx.db.remove_item(iid);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        if p.natal_item_id.as_deref() == Some(item_id) {
            p.natal_item_id = None;
        }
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
    let (owned, kind, tech_id, has_tech_id) = match ctx.db.items.get(iid) {
        Some(it) if it.owner_id.as_deref() == Some(p_str.as_str()) => {
            let explicit_tech = it.tech_id.as_deref().filter(|s| !s.is_empty()).or_else(|| {
                it.extras
                    .get(&"tech_id".to_owned())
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
                            .get(&"diagram_id".to_owned())
                            .and_then(Value::as_str)
                            .filter(|s| !s.is_empty())
                    })
                    .or(explicit_tech)
                    .or(it.template_id.as_deref()),
                _ => explicit_tech.or(it.template_id.as_deref()),
            };
            (
                true,
                it.kind.clone(),
                resolved_id.unwrap_or("").to_owned(),
                explicit_tech.is_some(),
            )
        }
        _ => (false, None, String::new(), false),
    };
    if !owned {
        return err("not_owned", format!("You own no manual {item_id}."));
    }
    let learnable = match kind.as_deref() {
        None => has_tech_id,
        Some(
            "manual" | "cong_phap" | "diagram" | "diagram_manual" | "blueprint"
            | "artifact_blueprint" | "pattern" | "talisman_pattern",
        ) => true,
        Some(_) => false,
    };
    if !learnable {
        return err("not_manual", format!("Item {item_id} is not a manual."));
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        match kind.as_deref() {
            Some("diagram" | "diagram_manual") if !tech_id.is_empty() => {
                p.known_diagrams.push(Value::String(tech_id.clone()));
            }
            Some("blueprint" | "artifact_blueprint") if !tech_id.is_empty() => {
                p.known_blueprints.push(Value::String(tech_id.clone()));
            }
            Some("pattern" | "talisman_pattern") if !tech_id.is_empty() => {
                p.known_talisman_patterns
                    .push(Value::String(tech_id.clone()));
            }
            _ => {
                let key = if tech_id.is_empty() {
                    item_id.to_owned()
                } else {
                    tech_id.clone()
                };
                p.techniques.insert(
                    key.clone(),
                    sim_data::records_entities::PersonTechRecord {
                        id: Some(key),
                        level: Some(1),
                        source: Some("manual".to_owned()),
                        ..sim_data::records_entities::PersonTechRecord::default()
                    },
                );
            }
        }
    }
    ack("learn_manual", format!("learned {tech_id}"))
}

pub fn set_cong_phap_slot(slot: &str, tech_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    if let Some(tid) = tech_id
        && !person.techniques.contains_key(&tid.to_owned())
    {
        return err("unknown_technique", "You do not know that technique.");
    }
    match slot {
        "main" => person.main_tech = tech_id.map(str::to_owned),
        "second" => person.second_tech = tech_id.map(str::to_owned),
        _ => match tech_id {
            Some(tid) => {
                if !person.aux_tech.iter().any(|x| x == tid) {
                    person.aux_tech.push(tid.to_owned());
                }
            }
            None => person.aux_tech.clear(),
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
    let mut pill_rank = -1_i64;
    if let Some(pi) = pill_item_id {
        let Some(iid) = parse_item_id(pi) else {
            return err("pill_not_owned", format!("pill '{pi}' is not owned"));
        };
        let p_str = pid.to_string();
        if ctx
            .db
            .items
            .get(iid)
            .is_none_or(|it| it.owner_id.as_deref() != Some(p_str.as_str()))
        {
            return err("pill_not_owned", format!("pill '{pi}' is not owned"));
        }
        let _ = ctx.db.remove_item(iid);
        pill_rank = person.realm_index.max(0);
    }
    let sheet = build_stat_sheet(gd, &person, &[]);
    let chance = breakthrough_chance(&person, gd, &sheet, pill_rank, use_talisman, 0.0)
        .total
        .clamp(0.0, 1.0);
    let roll = f64::from(ctx.rng.randf());
    if roll < chance {
        let next_stage = person.stage + 1;
        let next_realm = if next_stage >= 3 {
            (person.realm_index + 1).min(4)
        } else {
            person.realm_index
        };
        let wrapped_stage = if next_stage >= 3 { 0 } else { next_stage };
        let next_lvl = stage_first_level(gd, next_realm, wrapped_stage);
        if let Some(p) = ctx.db.people.get_mut(pid) {
            p.realm_index = next_realm;
            p.stage = wrapped_stage;
            p.level = next_lvl.max(p.level);
            p.level_peak = p.level_peak.max(p.level);
            p.tu_vi = 0.0;
            p.tree_points = Some(p.tree_points.unwrap_or(0) + 2);
        }
        ack(
            "attempt_breakthrough",
            format!("succeeded (chance={chance:.3}, roll={roll:.3})"),
        )
    } else {
        if let Some(p) = ctx.db.people.get_mut(pid) {
            p.tam_ma = (p.tam_ma + 8.0).clamp(0.0, 100.0);
            p.vitality = (p.vitality - 0.15).clamp(0.05, 1.0);
            p.failed_pills = p.failed_pills.saturating_add(1);
        }
        ack(
            "attempt_breakthrough",
            format!("failed (chance={chance:.3}, roll={roll:.3})"),
        )
    }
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
    let before = p.tam_ma;
    p.tam_ma = (before - 12.0).max(0.0);
    p.heart_demon_used = Some(json!(used + 1.0));
    let _ = MoneyCause::Custom("meditate".to_owned());
    ack(
        "meditate_heart_demon",
        format!("tam_ma {before:.1} -> {:.1}", p.tam_ma),
    )
}

pub fn choose_tribulation_reward(reward_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    if ctx.session.pending_tribulation_reward.is_null() {
        return err("no_tribulation_reward", "No tribulation reward is waiting.");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    ctx.session.pending_tribulation_reward = Value::Null;
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.tree_points = Some(p.tree_points.unwrap_or(0) + 1);
        p.extras.insert(
            "last_trib_reward".to_owned(),
            Value::String(reward_id.to_owned()),
        );
    }
    ack(
        "choose_tribulation_reward",
        format!("claimed reward {reward_id}"),
    )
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
    let _ = max_seasons;
    ack(
        "set_retreat_wake_prefs",
        format!("event={wake_on_event} cap={wake_on_season_cap} max={max_seasons}"),
    )
}
