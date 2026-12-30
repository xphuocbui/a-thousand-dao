//! Bound artifact discard, manual learning, and Cong Phap slot assignment split from `turn_cult.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_data::DataVal;
use sim_rules::character::linh_can::LinhCan;
use sim_rules::cultivation::cong_phap;

use super::turn_cult_equip::unequip_item_array;
use super::turn_cult_rewards::build_tech_def_from_template;
use super::{consume_one_item, is_item_available};
use crate::actions::{ActionCtx, ack, err, parse_item_id};
use crate::views::resolve_person_id;

/// Oracle `game_session.gd::_is_item_required_by_active_quest` (`RC15-5A-19`): `true` when an
/// active quest of `owner` names the item directly, in a slot, or in a stage not yet done.
fn is_required_by_active_quest(
    db: &sim_state::WorldDb,
    owner: &str,
    item_id: &str,
    named_id: &str,
) -> bool {
    let names_item = |get: &dyn Fn(&str) -> Option<Value>| {
        ["item_id", "unique_item_id", "target_item_id"]
            .iter()
            .any(|k| get(k).as_ref().and_then(Value::as_str) == Some(item_id))
    };
    let stage_needs = |st: &Value| {
        names_item(&|k| st.get(k).cloned())
            || st
                .get("item_ids")
                .and_then(Value::as_array)
                .is_some_and(|l| l.iter().any(|v| v.as_str() == Some(item_id)))
            || (!named_id.is_empty()
                && st.get("named_id").and_then(Value::as_str) == Some(named_id))
    };
    db.quests.iter().any(|(_, q)| {
        let text = |k: &str| q.fields.get(k).and_then(Value::as_str).unwrap_or("");
        let status = if text("status").is_empty() {
            text("state")
        } else {
            text("status")
        };
        if (text("player_id") != owner && text("owner_id") != owner)
            || !matches!(status, "active" | "orphaned")
        {
            return false;
        }
        if names_item(&|k| q.fields.get(k).cloned())
            || q.fields
                .get("slots")
                .and_then(Value::as_object)
                .is_some_and(|m| m.values().any(|v| v.as_str() == Some(item_id)))
        {
            return true;
        }
        let done = q
            .fields
            .get("stages_done")
            .or_else(|| q.fields.get("stage"))
            .and_then(Value::as_u64)
            .unwrap_or(0) as usize;
        [
            q.fields.get("stages"),
            q.fields.get("plan").and_then(|p| p.get("stages")),
        ]
        .into_iter()
        .flatten()
        .filter_map(Value::as_array)
        .any(|l| l.iter().skip(done).any(stage_needs))
    })
}

/// Discards a bound artifact the player no longer wants, refunding its side-tree points.
pub fn discard_bound_artifact(item_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("not_owned", "item is not owned");
    };
    let p_str = pid.to_string();
    let Some(snap) = ctx
        .db
        .items
        .get(iid)
        .filter(|it| {
            it.owner_id.as_deref() == Some(p_str.as_str())
                && it.lost != Some(true)
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && it.qty.unwrap_or(1.0).is_finite()
                && it.qty.unwrap_or(1.0) > 0.0
        })
        .cloned()
    else {
        return err("not_owned", "item is not owned");
    };
    if snap.kind.as_deref() != Some("artifact") {
        return err("not_artifact", "Only bound artifacts can be discarded.");
    }
    let is_qtok = snap.extras.get("quest_token").and_then(Value::as_bool) == Some(true)
        || snap.extras.get("is_quest_item").and_then(Value::as_bool) == Some(true)
        || snap
            .extras
            .get("quest_id")
            .and_then(Value::as_str)
            .is_some_and(|s| !s.is_empty());
    if is_qtok {
        return err("quest_token", "Quest tokens cannot be discarded.");
    }
    if snap.reserved.unwrap_or(false) || snap.consigned.unwrap_or(false) {
        return err(
            "item_locked",
            "Reserved or consigned items cannot be discarded.",
        );
    }
    if is_required_by_active_quest(ctx.db, &p_str, item_id, snap.named.as_deref().unwrap_or("")) {
        return err(
            "quest_required",
            "An active quest still needs this artifact.",
        );
    }
    let is_natal = ctx
        .db
        .people
        .get(pid)
        .is_some_and(|p| p.natal_item_id.as_deref() == Some(item_id));
    if snap.bound != Some(true) && !is_natal {
        return err("not_bound", "Only bound artifacts can be discarded here.");
    }
    let is_uniq = snap.unique == Some(true)
        || snap.extras.get("unique").and_then(Value::as_bool) == Some(true)
        || snap.named.as_deref().is_some_and(|nm| {
            !nm.is_empty()
                && ctx
                    .game_data
                    .and_then(|gd| gd.named_items.get_by_key(nm))
                    .is_some_and(|d| d.unique)
        });
    if is_uniq {
        if let Some(it) = ctx.db.items.get_mut(iid) {
            it.extras
                .insert("destroyed_year".to_owned(), json!(ctx.year));
        }
        let _ = ctx.db.set_item_owner(iid, None);
    } else {
        let _ = ctx.db.remove_item(iid);
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut all_ranks = crate::actions::dao::parse_side_tree_ranks(p);
        let mut pts = p.tree_points.unwrap_or(0).max(0) as u32;
        let refund = sim_rules::dao::side_tree::refund_item_tree(&mut all_ranks, &mut pts, item_id);
        if refund.removed {
            p.side_tree_ranks = Some(crate::actions::dao::encode_side_tree_ranks(&all_ranks));
            p.tree_points = Some(i64::from(pts));
        }
        let _ = unequip_item_array(p, item_id);
        if p.natal_item_id.as_deref() == Some(item_id) {
            p.natal_item_id = None;
            p.natal_seasons = Some(0.0);
            p.natal_base_seasons = Some(0);
            p.natal_paused = Some(false);
            p.natal_anchor_season = None;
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
        .filter(|it| is_item_available(it, &p_str))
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
    if !learnable || resolved_id.is_empty() {
        return err("not_manual", format!("Item {item_id} is not a manual."));
    }
    let gd_opt = ctx.game_data;
    let mut consume_scroll = false;
    match it.kind.as_deref() {
        Some("diagram" | "diagram_manual") => {
            let (min_realm, min_skill) = if let Some(gd) = gd_opt {
                let Some(ddef) = gd.crafting_diagrams.diagrams.get_by_key(&resolved_id) else {
                    return err(
                        "unknown_diagram",
                        format!("Unknown diagram '{resolved_id}'."),
                    );
                };
                let r_min = ddef
                    .fields
                    .get("realm_min")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(i64::from(ddef.realm_min));
                let s_min = ddef
                    .fields
                    .get("skill_min")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(i64::from(ddef.skill_min));
                (r_min, s_min)
            } else {
                (0, 0)
            };
            let Some(p) = ctx.db.people.get_mut(pid) else {
                return err("no_player", "character missing");
            };
            let known = p.known_diagrams.iter().any(|v| {
                v.as_str() == Some(resolved_id.as_str())
                    || v.get("id").and_then(Value::as_str) == Some(resolved_id.as_str())
            });
            if known {
                return err(
                    "already_known",
                    format!("You already know diagram '{resolved_id}'."),
                );
            }
            if p.realm_index < min_realm {
                return err("realm_too_low", format!("Needs realm {min_realm}."));
            }
            let tp_lv = p
                .skills
                .as_ref()
                .and_then(|m| m.get("tran_phap"))
                .map_or(0, |s| s.level);
            if tp_lv < min_skill {
                return err(
                    "skill_too_low",
                    format!("Needs Trận Pháp level {min_skill}."),
                );
            }
            p.known_diagrams.push(Value::String(resolved_id.clone()));
        }
        Some("blueprint" | "artifact_blueprint") => {
            if let Some(gd) = gd_opt {
                let Some(ndef) = gd.named_items.get_by_key(&resolved_id) else {
                    return err(
                        "unknown_blueprint",
                        format!("Unknown blueprint '{resolved_id}'."),
                    );
                };
                let rarity_offset = gd
                    .items_artifacts
                    .named
                    .get("rarity_offset")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(1);
                let unique_rarity_min = gd
                    .items_artifacts
                    .named
                    .get("unique_rarity_min")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(5);
                let implicit_unique = i64::from(ndef.grade) + rarity_offset >= unique_rarity_min;
                let non_craft_sources = !ndef.sources.is_empty()
                    && !ndef.sources.iter().any(|s| s.as_str() == Some("craft"));
                if ndef.unique || implicit_unique || non_craft_sources {
                    return err(
                        "not_craftable",
                        "Unique or non-craftable relics cannot be learned as blueprints.",
                    );
                }
            }
            let Some(p) = ctx.db.people.get_mut(pid) else {
                return err("no_player", "character missing");
            };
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
            consume_scroll = true;
        }
        Some("pattern" | "talisman_pattern") => {
            if let Some(gd) = gd_opt
                && !crate::actions::is_known_talisman_or_phu_bao_pattern(gd, &resolved_id)
            {
                return err(
                    "unknown_pattern",
                    format!("Unknown talisman pattern '{resolved_id}'."),
                );
            }
            let Some(p) = ctx.db.people.get_mut(pid) else {
                return err("no_player", "character missing");
            };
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
            consume_scroll = true;
        }
        _ => {
            if let Some(gd) = gd_opt
                && gd
                    .items_cong_phap
                    .templates
                    .get_by_key(&resolved_id)
                    .is_none()
            {
                return err(
                    "unknown_technique",
                    format!("Unknown technique '{resolved_id}'."),
                );
            }
            let Some(p) = ctx.db.people.get_mut(pid) else {
                return err("no_player", "character missing");
            };
            if p.techniques.contains_key(&resolved_id) {
                return err(
                    "already_known",
                    format!("You already know technique '{resolved_id}'."),
                );
            }
            let adapted = it
                .adapted_copy
                .or_else(|| it.extras.get("adapted_copy").and_then(Value::as_bool))
                .unwrap_or(false);
            let def = gd_opt
                .and_then(|gd| gd.items_cong_phap.templates.get_by_key(&resolved_id))
                .map(|tpl| build_tech_def_from_template(tpl, adapted));
            p.techniques.insert(
                resolved_id.clone(),
                sim_data::records_entities::PersonTechRecord {
                    id: Some(resolved_id.clone()),
                    level: Some(1),
                    layer: Some(1),
                    source: Some("manual".to_owned()),
                    adapted_copy: adapted.then_some(true).or(Some(false)),
                    def: def.map(std::sync::Arc::new),
                    ..sim_data::records_entities::PersonTechRecord::default()
                },
            );
        }
    }
    if consume_scroll {
        consume_one_item(ctx, iid);
    }
    let codex_book = match it.kind.as_deref() {
        Some(
            "diagram" | "diagram_manual" | "blueprint" | "artifact_blueprint" | "pattern"
            | "talisman_pattern",
        ) => "recipes",
        _ => "techniques",
    };
    let _ = crate::codex_discovery::record_codex_discovery(
        ctx.session,
        ctx.db,
        codex_book,
        &resolved_id,
        "known",
    );
    ack("learn_manual", format!("learned {resolved_id}"))
}

pub fn set_cong_phap_slot(slot: &str, tech_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let (confirm_prefix, raw_slot) = match slot.trim().strip_prefix("confirm:") {
        Some(rest) => (true, rest.trim()),
        None => (false, slot.trim()),
    };
    let (slot_kind, aux_idx) = if let Some(rest) = raw_slot.strip_prefix("aux:") {
        let Ok(i) = rest.parse::<usize>() else {
            return err("invalid_slot", format!("Invalid technique slot '{slot}'."));
        };
        ("aux", i)
    } else if matches!(raw_slot, "main" | "second" | "aux") {
        (raw_slot, 0)
    } else {
        return err("invalid_slot", format!("Invalid technique slot '{slot}'."));
    };
    let key = tech_id.unwrap_or("").trim();
    if let Some(gd) = ctx.game_data {
        let Some(tslot) =
            sim_rules::cultivation::cong_phap_progress::TechSlot::parse(slot_kind, aux_idx)
        else {
            return err("invalid_slot", format!("Invalid technique slot '{slot}'."));
        };
        let Some((prev_main, prev_second, prev_aux, confirm_flag)) =
            ctx.db.people.get_mut(pid).map(|p| {
                let cf = p
                    .extras
                    .shift_remove("confirm_lethal_slot")
                    .and_then(|v| v.as_bool())
                    == Some(true);
                (
                    p.main_tech.clone(),
                    p.second_tech.clone(),
                    p.aux_tech.clone(),
                    cf,
                )
            })
        else {
            return err("no_player", "character missing");
        };
        let confirmed = confirm_prefix || confirm_flag;
        if let Some(p) = ctx.db.people.get_mut(pid)
            && let Err(r) = sim_rules::cultivation::cong_phap_progress::set_slot(p, gd, tslot, key)
        {
            return err(r.code, r.message);
        }
        // RC14-5A-31: Preview post-swap lifespan; refuse `needs_confirm` if `<= age` unconfirmed.
        if let Some(p_after) = ctx.db.people.get(pid).cloned() {
            let sh = crate::views::fight::fight_compile::build_full_sheet(
                &p_after,
                ctx.db,
                gd,
                crate::views::fight::fight_compile::CompileGraphs {
                    dao_graph: ctx.dao_graph,
                    mastery_idx: ctx.mastery_idx,
                    way_catalog: ctx.way_catalog,
                    ..crate::views::fight::fight_compile::CompileGraphs::default()
                },
            );
            let cap = sim_rules::character::lifespan_max(&p_after, gd, &sh).total;
            if cap <= p_after.age {
                if !confirmed {
                    if let Some(p) = ctx.db.people.get_mut(pid) {
                        p.main_tech = prev_main;
                        p.second_tech = prev_second;
                        p.aux_tech = prev_aux;
                    }
                    return err(
                        "needs_confirm",
                        format!(
                            "Your lifespan falls to {}; you are {}: this change would end your life.",
                            cap as i64, p_after.age as i64
                        ),
                    );
                }
                super::turn_cult_death::end_player_life(
                    ctx,
                    pid,
                    format!("Thọ nguyên cạn kiệt ở tuổi {}", p_after.age as i64),
                    None,
                    "player_old_age",
                    false,
                );
            }
        }
        return ack("set_cong_phap_slot", format!("{raw_slot} updated"));
    }
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let lc = LinhCan::from_person(&person);
    if !key.is_empty() {
        // IC-W15-M1-BOUNDARY: resolve authored techniques through `GameData` when it is loaded.
        let entry = match ctx.game_data {
            Some(gd) => cong_phap::technique_entry_with_gd(&person, key, gd),
            None => cong_phap::technique_entry(&person, key),
        };
        let Some(tview) = entry else {
            return err("unknown_technique", "You do not know that technique.");
        };
        if !cong_phap::usable(&lc, &tview) {
            return err(
                "unusable_technique",
                "Your spiritual root does not match this technique.",
            );
        }
    }
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    match slot_kind {
        "main" => p.main_tech = (!key.is_empty()).then(|| key.to_owned()),
        "second" => p.second_tech = (!key.is_empty()).then(|| key.to_owned()),
        _ => {
            if p.aux_tech.len() <= aux_idx {
                p.aux_tech.resize(aux_idx + 1, String::new());
            }
            p.aux_tech[aux_idx] = key.to_owned();
        }
    }
    ack("set_cong_phap_slot", format!("{slot} updated"))
}
