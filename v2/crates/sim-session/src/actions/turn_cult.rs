//! Character loadout, item consumption, technique slotting, cultivation & breakthrough handlers.

#[path = "turn_cult_items.rs"]
mod turn_cult_items;

use serde_json::{Value, json};
use sim_api::Reply;
use sim_combat::tribulation::{
    TribulationBossWave, TribulationRunParams, effective_pool_mult, run_tribulation,
};
use sim_combat::tribulation_rules::{
    bosses_for_step, compile_tribulation_boss, compute_tribulation_id, draw_waves_for_step,
    is_tribulation_enabled, reward_choices_from_bosses, step_for_realm,
};
use sim_data::{DataVal, ItemRecord};
use sim_rules::character::stat_sheet::{SheetContext, build_with_context};
use sim_rules::crafting::herbs::{herb_def_from_gd, herb_equiv_params_from_gd, value_at};
use sim_rules::cultivation::ladder::{at_bottleneck, stage_first_level};
use sim_rules::cultivation::rules::breakthrough_chance;
use sim_state::MoneyCause;
use sim_world::build_gen::{on_breakthrough, on_stage_up};

use self::turn_cult_items::{
    apply_real_pill_effect, apply_real_treasure_effect, materialize_tribulation_reward,
};
use crate::actions::{ActionCtx, ack, err, parse_item_id};
use crate::views::fight::{
    CompileGraphs, compile_person_profile_with_env, get_or_compile_combat_env,
};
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
    if item.reserved.unwrap_or(false) || item.consigned.unwrap_or(false) {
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

    let (msg, consume_one) = match kind {
        "pill" => {
            let Some(gd) = ctx.game_data else {
                return err("game_data_not_loaded", "pill effects require GameData");
            };
            match apply_real_pill_effect(pid, &item, &tpl_id, gd, ctx) {
                Ok(m) => (m, true),
                Err((code, msg)) => return err(code, msg),
            }
        }
        "treasure" => {
            let Some(gd) = ctx.game_data else {
                return err("game_data_not_loaded", "treasure effects require GameData");
            };
            match apply_real_treasure_effect(pid, &item, &tpl_id, target_id, gd, ctx) {
                Ok(m) => (m, true),
                Err((code, msg)) => return err(code, msg),
            }
        }
        "herb" => {
            let Some(gd) = ctx.game_data else {
                return err("game_data_not_loaded", "herb effects require GameData");
            };
            let age = item.age.unwrap_or(1.0);
            let val = herb_def_from_gd(gd, &tpl_id)
                .map(|hd| value_at(&hd, age, herb_equiv_params_from_gd(gd)))
                .unwrap_or_else(|| item.value.unwrap_or(2.0).max(1.0));
            let tu_vi_gain = (val * 1.5).max(1.0);
            let heal = (val * 0.002).clamp(0.01, 0.25);
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.tu_vi = (p.tu_vi + tu_vi_gain).max(0.0);
                p.vitality = (p.vitality + heal).clamp(0.0, 1.0);
            }
            (
                format!(
                    "absorbed herb {tpl_id}: +{tu_vi_gain:.1} tu_vi, +{:.0}% vitality",
                    heal * 100.0
                ),
                true,
            )
        }
        "consumable" | "talisman" => {
            let heal = item
                .extras
                .get(&"heal".to_owned())
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let tu_vi = item
                .extras
                .get(&"tu_vi".to_owned())
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let dd = item
                .extras
                .get(&"dan_doc".to_owned())
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.vitality = (p.vitality + heal).clamp(0.0, 1.0);
                p.dan_doc = (p.dan_doc + dd).max(0.0);
                p.tu_vi = (p.tu_vi + tu_vi).max(0.0);
            }
            (format!("used {item_id}"), true)
        }
        _ => return err("not_usable", format!("Item {item_id} is not consumable.")),
    };

    if consume_one {
        let qty = item.qty.unwrap_or(1.0);
        if qty <= 1.0 {
            let _ = ctx.db.remove_item(iid);
        } else if let Some(it) = ctx.db.items.get_mut(iid) {
            it.qty = Some(qty - 1.0);
        }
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
        let Some(pill_it) = ctx
            .db
            .items
            .get(iid)
            .filter(|it| it.owner_id.as_deref() == Some(p_str.as_str()))
            .cloned()
        else {
            return err("pill_not_owned", format!("pill '{pi}' is not owned"));
        };
        let p_tpl = pill_it
            .template_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| pill_it.template.as_ref().and_then(Value::as_str))
            .unwrap_or("");
        if let Some(rec) = gd.items_recipes.recipes.get_by_key(p_tpl)
            && rec.effect.get(&"type".to_owned()).and_then(DataVal::as_str) != Some("breakthrough")
        {
            return err(
                "invalid_pill",
                format!("{} is not a breakthrough pill.", rec.name),
            );
        }
        let qty = pill_it.qty.unwrap_or(1.0);
        if qty <= 1.0 {
            let _ = ctx.db.remove_item(iid);
        } else if let Some(it) = ctx.db.items.get_mut(iid) {
            it.qty = Some(qty - 1.0);
        }
        pill_rank = pill_it
            .quality
            .as_ref()
            .and_then(Value::as_i64)
            .unwrap_or_else(|| person.realm_index.max(0));
    }
    let owned_items: Vec<ItemRecord> = ctx
        .db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&id| ctx.db.items.get(id).cloned())
        .collect();
    let sheet = build_with_context(
        gd,
        &person,
        &SheetContext {
            items: &owned_items,
            ..SheetContext::default()
        },
        &[],
    );
    let chance = breakthrough_chance(&person, gd, &sheet, pill_rank, use_talisman, 0.0)
        .total
        .clamp(0.0, 1.0);
    let roll = f64::from(ctx.rng.randf());
    if roll < chance {
        let next_stage = person.stage + 1;
        let advancing_realm = next_stage >= 3;
        let next_realm = if advancing_realm {
            (person.realm_index + 1).min(4)
        } else {
            person.realm_index
        };
        let wrapped_stage = if advancing_realm { 0 } else { next_stage };
        let next_lvl = stage_first_level(gd, next_realm, wrapped_stage);

        // Trigger real sim_combat::tribulation when tribulation_rules.json defines a step for this realm.
        if advancing_realm
            && ctx.session.tribulation_enabled
            && is_tribulation_enabled(gd)
            && let Some(step) = step_for_realm(gd, person.realm_index)
        {
            let pool = bosses_for_step(gd, &step.id);
            let tk_id =
                compute_tribulation_id(ctx.seed as i64, &person.id, &step.id, ctx.abs_season());
            let drawn = draw_waves_for_step(&pool, step.wave_count, tk_id);
            if !drawn.is_empty()
                && let Ok((k, lib)) = get_or_compile_combat_env(gd)
                && let Ok(player_prof) = compile_person_profile_with_env(
                    &person,
                    ctx.db,
                    gd,
                    &k,
                    &lib,
                    CompileGraphs {
                        dao_graph: ctx.dao_graph,
                        mastery_idx: ctx.mastery_idx,
                        way_catalog: ctx.way_catalog,
                    },
                )
            {
                let mut waves = Vec::with_capacity(drawn.len());
                for (idx, bdef) in drawn.iter().enumerate() {
                    let (m_eff, _, _) = effective_pool_mult(
                        bdef.boss_pool_mult,
                        step.pool_ramp,
                        idx + 1,
                        step.m_cap,
                    );
                    let mut kb = k.clone();
                    if let Ok(bp) = compile_tribulation_boss(
                        bdef,
                        step.to_realm_index.max(0) as usize,
                        m_eff,
                        &mut kb,
                        &lib,
                    ) {
                        waves.push(TribulationBossWave {
                            boss_id: bdef.id.clone(),
                            profile: bp,
                        });
                    }
                }
                if !waves.is_empty() {
                    let tk_res = run_tribulation(
                        &player_prof,
                        &waves,
                        &TribulationRunParams {
                            world_seed: ctx.seed as i64,
                            tribulation_id: tk_id,
                            start_vitality: person.vitality,
                            rest_pulses: step.rest_pulses,
                            ..TribulationRunParams::default()
                        },
                        &k,
                    );
                    let summary = json!({
                        "step_id": step.id,
                        "survived": tk_res.survived,
                        "waves_cleared": tk_res.waves_cleared,
                        "wave_count": tk_res.wave_count,
                        "fatal_wave": tk_res.fatal_wave,
                        "fatal_boss_id": tk_res.fatal_boss_id,
                    });
                    if !tk_res.survived {
                        if let Some(p) = ctx.db.people.get_mut(pid) {
                            p.vitality = (p.vitality - 0.35).clamp(0.05, 1.0);
                            p.tam_ma = (p.tam_ma + 12.0).clamp(0.0, 100.0);
                            p.failed_pills = p.failed_pills.saturating_add(1);
                            p.extras
                                .insert("last_tribulation_result".to_owned(), summary);
                        }
                        return ack(
                            "attempt_breakthrough",
                            format!(
                                "tribulation failed at wave {}/{} against {}",
                                tk_res.fatal_wave, tk_res.wave_count, tk_res.fatal_boss_id
                            ),
                        );
                    }
                    let choices = reward_choices_from_bosses(&drawn);
                    ctx.session.pending_tribulation_reward = json!({
                        "step_id": step.id,
                        "choices": choices.iter().map(|c| json!({
                            "reward_id": c.reward_id,
                            "kind": c.kind,
                            "template": c.template,
                            "qty": c.qty,
                            "rarity": c.rarity,
                            "label": c.label,
                            "summary": c.summary,
                        })).collect::<Vec<_>>(),
                    });
                    if let Some(p) = ctx.db.people.get_mut(pid) {
                        let mods: Vec<Value> = step
                            .tempered_buff_mods
                            .iter()
                            .map(|(st, val)| json!({"stat": st, "value": val}))
                            .collect();
                        let mut buffs = p
                            .tribulation_buffs
                            .as_ref()
                            .and_then(Value::as_array)
                            .cloned()
                            .unwrap_or_default();
                        buffs.push(json!({
                            "source": step.tempered_buff_source,
                            "label": step.tempered_buff_label,
                            "mods": mods,
                        }));
                        p.tribulation_buffs = Some(Value::Array(buffs));
                        p.extras
                            .insert("last_tribulation_result".to_owned(), summary);
                        let ms = p.player_milestones.get_or_insert_with(|| json!({}));
                        if let Some(mobj) = ms.as_object_mut() {
                            mobj.insert(
                                "player_tribulation_survived".to_owned(),
                                Value::Bool(true),
                            );
                        }
                    }
                }
            }
        }

        if let Some(p) = ctx.db.people.get_mut(pid) {
            p.realm_index = next_realm;
            p.stage = wrapped_stage;
            p.level = next_lvl.max(p.level);
            p.level_peak = p.level_peak.max(p.level);
            p.tu_vi = 0.0;
            p.tree_points = Some(p.tree_points.unwrap_or(0) + 2);
        }
        if let Some(graph) = ctx.dao_graph {
            if advancing_realm {
                let _ = on_breakthrough(ctx.db, pid, graph, gd, ctx.seed, ctx.abs_season());
            } else {
                let _ = on_stage_up(ctx.db, pid, graph, gd, ctx.seed, ctx.abs_season());
            }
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
    let pending = ctx.session.pending_tribulation_reward.clone();
    let chosen = pending
        .get("choices")
        .and_then(Value::as_array)
        .and_then(|arr| {
            if let Ok(idx) = reward_id.trim().parse::<usize>()
                && let Some(c) = arr.get(idx)
            {
                return Some(c.clone());
            }
            arr.iter()
                .find(|c| {
                    c.get("reward_id").and_then(Value::as_str) == Some(reward_id)
                        || c.get("template").and_then(Value::as_str) == Some(reward_id)
                })
                .cloned()
        });
    let Some(choice) = chosen else {
        if pending
            .get("choices")
            .and_then(Value::as_array)
            .is_some_and(|a| !a.is_empty())
        {
            return err(
                "invalid_reward",
                format!("Unknown tribulation reward '{reward_id}'."),
            );
        }
        ctx.session.pending_tribulation_reward = Value::Null;
        if let Some(p) = ctx.db.people.get_mut(pid) {
            p.tree_points = Some(p.tree_points.unwrap_or(0) + 1);
            p.extras.insert(
                "last_trib_reward".to_owned(),
                Value::String(reward_id.to_owned()),
            );
        }
        return ack(
            "choose_tribulation_reward",
            format!("claimed reward {reward_id}"),
        );
    };

    let (tpl, resolved_name, qty) = materialize_tribulation_reward(pid, reward_id, &choice, ctx);
    ctx.session.pending_tribulation_reward = Value::Null;
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras
            .insert("last_trib_reward".to_owned(), Value::String(tpl));
    }
    ack(
        "choose_tribulation_reward",
        format!("claimed tribulation reward {resolved_name} x{qty:.0}"),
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
