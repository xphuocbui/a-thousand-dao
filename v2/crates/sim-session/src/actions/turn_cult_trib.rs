//! Tribulation execution, ascension, and reward materialization helpers for `turn_cult`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_combat::tribulation::{
    TribulationBossWave, TribulationRunParams, effective_pool_mult, run_tribulation,
};
use sim_combat::tribulation_rules::{
    TribulationStepConfig, bosses_for_step, compile_tribulation_boss,
    compute_tribulation_id_with_setup, draw_waves_slotted, reward_choices_from_bosses, step_by_id,
};
use sim_core::{IdKey, ItemId, PersonId};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};

use crate::actions::{ActionCtx, ack, err};
use crate::views::fight::{
    CompileGraphs, compile_person_profile_with_env, get_or_compile_combat_env,
};
use crate::views::resolve_person_id;

pub(super) fn run_tribulation_step(
    pid: PersonId,
    person: &PersonRecord,
    step: &TribulationStepConfig,
    gd: &GameData,
    ctx: &mut ActionCtx<'_>,
) -> Result<bool, (&'static str, String)> {
    let pool = bosses_for_step(gd, &step.id);
    let tk_id = compute_tribulation_id_with_setup(
        ctx.seed as i64,
        &person.id,
        &step.id,
        ctx.abs_season(),
        0,
    );
    let drawn = draw_waves_slotted(&pool, step.wave_count, tk_id, step.wave_slots);
    if drawn.is_empty() {
        return Err((
            "tribulation_compile_failed",
            format!("No bosses available for '{}'.", step.id),
        ));
    }
    let (k, lib) = get_or_compile_combat_env(gd).map_err(|e| ("tribulation_compile_failed", e))?;
    let player_prof = compile_person_profile_with_env(
        person,
        ctx.db,
        gd,
        &k,
        &lib,
        CompileGraphs {
            dao_graph: ctx.dao_graph,
            mastery_idx: ctx.mastery_idx,
            way_catalog: ctx.way_catalog,
            ..CompileGraphs::default()
        },
    )
    .map_err(|e| ("tribulation_compile_failed", e))?;
    let mut waves = Vec::with_capacity(drawn.len());
    for (idx, bdef) in drawn.iter().enumerate() {
        let (m_eff, _, _) =
            effective_pool_mult(bdef.boss_pool_mult, step.pool_ramp, idx + 1, step.m_cap);
        let mut kb = k.clone();
        let bp = compile_tribulation_boss(
            bdef,
            step.to_realm_index.max(0) as usize,
            m_eff,
            &mut kb,
            &lib,
        )
        .map_err(|e| ("tribulation_compile_failed", e))?;
        waves.push(TribulationBossWave {
            boss_id: bdef.id.clone(),
            profile: bp,
        });
    }
    if waves.len() != drawn.len() {
        return Err((
            "tribulation_compile_failed",
            "Failed to compile all tribulation waves.".to_owned(),
        ));
    }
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
            p.alive = false;
            p.vitality = 0.0;
            p.death_cause = Some(format!(
                "Thiên Kiếp ({}, đợt {} — {})",
                step.name, tk_res.fatal_wave, tk_res.fatal_boss_id
            ));
            p.extras
                .insert("last_tribulation_result".to_owned(), summary);
        }
        ctx.db.rebuild_indices();
        return Ok(false);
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
            "quality": c.quality,
            "age": c.age,
            "tier": c.tier,
            "way_id": c.way_id,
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
        buffs.retain(|b| b.get("step_id").and_then(Value::as_str) != Some(step.id.as_str()));
        buffs.push(json!({
            "step_id": step.id,
            "source": step.tempered_buff_source,
            "label": step.tempered_buff_label,
            "mods": mods,
        }));
        p.tribulation_buffs = Some(Value::Array(buffs));
        p.extras
            .insert("last_tribulation_result".to_owned(), summary);
        let ms = p.player_milestones.get_or_insert_with(|| json!({}));
        if let Some(mobj) = ms.as_object_mut() {
            mobj.insert("player_tribulation_survived".to_owned(), Value::Bool(true));
        }
    }
    Ok(true)
}

pub(super) fn attempt_ascension_inner(ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(gd) = ctx.game_data else {
        return err("game_data_not_loaded", "ascension requires GameData");
    };
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let Some(step) = step_by_id(gd, "hoa_than_to_ascension") else {
        return err(
            "ascension_unavailable",
            "Ascension tribulation step not configured.",
        );
    };
    if person.realm_index < 4 || person.level < step.required_level.max(110) {
        return err(
            "not_ready_for_ascension",
            "Must reach Hóa Thần Lv 110 to attempt ascension.",
        );
    }
    match run_tribulation_step(pid, &person, &step, gd, ctx) {
        Ok(true) => {
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.extras.insert("ascended".to_owned(), Value::Bool(true));
                p.extras.insert(
                    "ending_kind".to_owned(),
                    Value::String("ascension".to_owned()),
                );
            }
            ack(
                "attempt_ascension",
                "Ascension tribulation survived!".to_owned(),
            )
        }
        Ok(false) => ack(
            "attempt_ascension",
            "Ascension tribulation claimed your life.".to_owned(),
        ),
        Err((code, msg)) => err(code, msg),
    }
}

pub(super) fn choose_tribulation_reward_inner(reward_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    if ctx.session.pending_tribulation_reward.is_null() {
        return err("no_tribulation_reward", "No tribulation reward is waiting.");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let pending = ctx.session.pending_tribulation_reward.clone();
    let Some(arr) = pending.get("choices").and_then(Value::as_array) else {
        return err(
            "invalid_reward",
            "Pending tribulation reward has no choices.",
        );
    };
    if arr.is_empty() {
        return err(
            "invalid_reward",
            "Pending tribulation reward has no choices.",
        );
    }
    let chosen = if let Ok(idx) = reward_id.trim().parse::<usize>() {
        arr.get(idx).cloned()
    } else {
        arr.iter()
            .find(|c| {
                c.get("reward_id").and_then(Value::as_str) == Some(reward_id)
                    || c.get("template").and_then(Value::as_str) == Some(reward_id)
            })
            .cloned()
    };
    let Some(choice) = chosen else {
        return err(
            "invalid_reward",
            format!("Unknown tribulation reward '{reward_id}'."),
        );
    };
    let (tpl, resolved_name, qty) =
        match materialize_tribulation_reward(pid, reward_id, &choice, ctx) {
            Ok(res) => res,
            Err((code, msg)) => return err(code, msg),
        };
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

fn materialize_tribulation_reward(
    pid: PersonId,
    reward_id: &str,
    choice: &Value,
    ctx: &mut ActionCtx<'_>,
) -> Result<(String, String, f64), (&'static str, String)> {
    let kind = choice
        .get("kind")
        .and_then(Value::as_str)
        .unwrap_or("treasure");
    let tpl = choice
        .get("template")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(reward_id);
    let qty = choice
        .get("qty")
        .and_then(Value::as_u64)
        .unwrap_or(1)
        .max(1) as f64;
    let rarity = choice.get("rarity").and_then(Value::as_i64).unwrap_or(3);
    let quality = choice.get("quality").and_then(Value::as_i64);
    let age = choice.get("age").and_then(Value::as_f64);
    let tier = choice.get("tier").and_then(Value::as_i64);
    let label = choice
        .get("label")
        .and_then(Value::as_str)
        .unwrap_or(tpl)
        .to_owned();

    let Some(gd) = ctx.game_data else {
        return Err((
            "game_data_not_loaded",
            "reward materialization requires GameData".to_owned(),
        ));
    };
    let mut item = ItemRecord {
        owner_id: Some(pid.to_string()),
        kind: Some(kind.to_owned()),
        template_id: Some(tpl.to_owned()),
        qty: Some(qty),
        rarity: Some(rarity),
        ..ItemRecord::default()
    };
    match kind {
        "treasure" => {
            let Some(t) = gd.items_treasures.get_by_key(tpl) else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown treasure template '{tpl}'."),
                ));
            };
            item.name = Some(t.name.clone());
            item.value = Some(t.base_value);
        }
        "material" => {
            let Some(m) = gd.items_materials.get_by_key(tpl) else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown material template '{tpl}'."),
                ));
            };
            item.name = Some(m.name.clone());
            item.value = Some(m.base_value);
            if !m.element.is_empty() {
                item.element = Some(m.element.clone());
            }
        }
        "herb" => {
            let Some(h) = gd.items_herbs.herbs.get_by_key(tpl) else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown herb template '{tpl}'."),
                ));
            };
            item.name = Some(h.name.clone());
            item.value = Some(h.base_value);
            item.age = Some(age.unwrap_or(h.mature_years));
            if !h.element.is_empty() {
                item.element = Some(h.element.clone());
            }
        }
        "pill" => {
            let Some(r) = gd.items_recipes.recipes.get_by_key(tpl) else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown pill template '{tpl}'."),
                ));
            };
            item.name = Some(r.name.clone());
            item.value = Some(r.price);
            item.quality = Some(json!(quality.unwrap_or(0)));
        }
        "talisman" => {
            let found = gd
                .crafting_talismans
                .config
                .get("talismans")
                .and_then(DataVal::as_list)
                .and_then(|l| {
                    l.iter()
                        .find(|t| t.get("id").and_then(DataVal::as_str) == Some(tpl))
                });
            let Some(tdef) = found else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown talisman template '{tpl}'."),
                ));
            };
            item.name = Some(
                tdef.get("name")
                    .and_then(DataVal::as_str)
                    .unwrap_or(&label)
                    .to_owned(),
            );
            item.value = Some(
                tdef.get("base_value")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(100.0),
            );
            item.tier = tier.or_else(|| tdef.get("fixed_tier").and_then(DataVal::as_i64));
        }
        "artifact" => {
            let Some(n) = gd.named_items.get_by_key(tpl) else {
                return Err((
                    "unknown_reward_template",
                    format!("Unknown artifact template '{tpl}'."),
                ));
            };
            item.name = Some(n.name.clone());
            item.named = Some(n.id.clone());
            item.base = Some(n.base.clone());
            item.grade = Some(i64::from(n.grade));
            item.tier = tier.or(Some(i64::from(n.grade)));
            if !n.element.is_empty() {
                item.element = Some(n.element.clone());
            }
            item.value = Some(800.0 * (i64::from(n.grade).max(1) as f64));
        }
        _ => {
            return Err((
                "unknown_reward_kind",
                format!("Unknown reward kind '{kind}'."),
            ));
        }
    }
    let resolved_name = item.name.clone().unwrap_or(label);
    let raw_iid = ctx.db.alloc_id("items");
    if let Some(iid) = ItemId::from_raw(raw_iid) {
        item.id = iid.to_string();
        ctx.db.upsert_item(iid, item);
    }
    Ok((tpl.to_owned(), resolved_name, qty))
}

pub(super) fn build_tech_def_from_template(
    tpl: &sim_data::CongPhapTemplateDef,
    adapted_copy: bool,
) -> sim_data::records_entities::PersonTechDefRecord {
    use sim_combat::compiler::constants::data_val_to_json;
    let names = tpl
        .names
        .as_list()
        .map(|l| {
            l.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let layers = tpl.layers.as_i64().unwrap_or(6).max(1);
    let abilities = tpl
        .abilities
        .iter()
        .filter_map(|ab| {
            let aid = ab.get("ability_id").and_then(DataVal::as_str)?.to_owned();
            let ul = ab
                .get("unlock_layer")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0);
            Some(sim_data::records_entities::ItemAbilityEntry {
                ability_id: aid,
                unlock_layer: ul,
            })
        })
        .collect();
    let bonuses = tpl
        .bonuses
        .iter()
        .filter_map(|bn| {
            let stat = bn.get("stat").and_then(DataVal::as_str)?.to_owned();
            let value = bn.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
            Some(sim_data::records_entities::ItemBonusEntry { stat, value })
        })
        .collect();
    let passives =
        (!tpl.passives.is_empty()).then(|| tpl.passives.iter().map(data_val_to_json).collect());
    sim_data::records_entities::PersonTechDefRecord {
        tech_id: tpl.id.clone(),
        name: tpl.name.clone(),
        tier: i64::from(tpl.tier),
        tier_name: String::new(),
        tech_kind: tpl.tech_kind.clone(),
        layers,
        names,
        origin: "manual".to_owned(),
        adapted_copy,
        abilities,
        bonuses,
        effects: tpl.effects.iter().map(data_val_to_json).collect(),
        passives,
        seal_clusters: tpl.seal_clusters.iter().map(data_val_to_json).collect(),
    }
}

pub(super) fn check_realm_condition(person: &PersonRecord, gd: &GameData) -> Result<(), String> {
    let next_idx = (person.realm_index + 1).max(0) as usize;
    let Some(cond) = gd
        .realms
        .iter()
        .nth(next_idx)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
        .and_then(|er| er.get("condition"))
    else {
        return Ok(());
    };
    let ctype = cond.get("type").and_then(DataVal::as_str).unwrap_or("");
    let cval = cond.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
    match ctype {
        "tam_ma_max" if person.tam_ma > cval => Err(format!(
            "Heart demon (tam_ma {:.0}) must be <= {cval:.0}.",
            person.tam_ma
        )),
        "density_min" => {
            let density = person
                .extras
                .get("local_density")
                .and_then(Value::as_f64)
                .unwrap_or(cval);
            if density < cval {
                Err(format!(
                    "Local linh khí density ({density:.2}) must be >= {cval:.2}."
                ))
            } else {
                Ok(())
            }
        }
        _ => Ok(()),
    }
}

pub(super) fn find_pha_canh_talisman(pid: PersonId, ctx: &ActionCtx<'_>) -> Option<ItemId> {
    let p_str = pid.to_string();
    ctx.db.items_by_owner(&p_str).iter().copied().find(|&iid| {
        ctx.db.items.get(iid).is_some_and(|it| {
            it.kind.as_deref() == Some("talisman")
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && !it.reserved.unwrap_or(false)
                && !it.consigned.unwrap_or(false)
                && (it.template_id.as_deref() == Some("pha_canh")
                    || it.template.as_ref().and_then(Value::as_str) == Some("pha_canh"))
        })
    })
}

pub(super) fn consume_one_item(ctx: &mut ActionCtx<'_>, iid: ItemId) {
    let qty = ctx.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0);
    if qty <= 1.0 {
        let _ = ctx.db.remove_item(iid);
    } else if let Some(it) = ctx.db.items.get_mut(iid) {
        it.qty = Some(qty - 1.0);
    }
}
