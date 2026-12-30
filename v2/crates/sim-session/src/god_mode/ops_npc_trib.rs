//! Tribulation divine operation & catalog item hydrator extracted from `god_mode/ops_npc.rs`.

use serde_json::{Value, json};
use sim_core::ItemId;
use sim_data::{
    CopingTraitRecord, DataVal, GainedTraitRecord, GameData, ItemRecord, NpcTraitsRecord,
    RatingRecord, TalentTraitRecord,
};
use sim_rules::crafting::talismans::talisman_tier_value_gd;
use sim_world::demographics::{DeathRequest, npc_death};

use crate::SimHost;

use super::super::{
    display, log_divine_event, log_divine_event_with_data, mark_person_divine_touched,
};
use super::{GodModeArgs, abs_season, parse_living_person, refresh_person_power};

/// Hydrates a non-named catalog item for `op_spawn_item` with real `rarity`, `tier`, `grade`,
/// `base`, `element`, `attack`/`defense`, and `value` from `GameData` (`RC14-5B-14`).
pub(super) fn build_spawned_catalog_item(
    gd: &GameData,
    iid: ItemId,
    template: &str,
    owner_id: String,
    qty: f64,
    target_realm: i64,
) -> Option<ItemRecord> {
    let tier = target_realm.clamp(0, gd.realms.len().saturating_sub(1) as i64);
    let tier_mult: f64 = [1.0, 2.5, 6.0, 15.0, 40.0][(tier as usize).min(4)];
    if let Some(d) = gd.combat_items.get_by_key(template) {
        let is_armor = matches!(d.role.as_str(), "body_gear" | "armor" | "robe" | "shield");
        let base_stat = (12.0 * tier_mult).round();
        let val = (100.0 * tier_mult).round();
        return Some(ItemRecord {
            id: iid.to_string(),
            template_id: Some(template.to_owned()),
            name: Some(d.name.clone()),
            kind: Some("artifact".to_owned()),
            base: Some(if d.role.is_empty() {
                template.to_owned()
            } else {
                d.role.clone()
            }),
            owner_id: Some(owner_id),
            qty: Some(qty),
            tier: Some(tier),
            grade: Some(1),
            rarity: Some(1),
            attack: (!is_armor).then_some(base_stat),
            defense: is_armor.then_some(base_stat),
            value: Some(val),
            v_q0: Some(val),
            ..ItemRecord::default()
        });
    }
    if let Some(d) = gd.items_recipes.recipes.get_by_key(template) {
        let p_tier = (i64::from(d.min_level) / 2).clamp(0, 4);
        let val = d.price.max(20.0);
        return Some(ItemRecord {
            id: iid.to_string(),
            template_id: Some(template.to_owned()),
            name: Some(d.name.clone()),
            kind: Some("pill".to_owned()),
            owner_id: Some(owner_id),
            qty: Some(qty),
            tier: Some(p_tier),
            grade: Some(1),
            rarity: Some(1),
            value: Some(val),
            v_q0: Some(val),
            ..ItemRecord::default()
        });
    }
    if let Some(d) = gd.items_herbs.herbs.get_by_key(template) {
        let val = d.base_value.max(5.0);
        return Some(ItemRecord {
            id: iid.to_string(),
            template_id: Some(template.to_owned()),
            name: Some(d.name.clone()),
            kind: Some("herb".to_owned()),
            element: (!d.element.is_empty()).then(|| d.element.clone()),
            owner_id: Some(owner_id),
            qty: Some(qty),
            rarity: Some(i64::from(d.rarity)),
            age: Some(d.mature_years.max(1.0)),
            value: Some(val),
            v_q0: Some(val),
            ..ItemRecord::default()
        });
    }
    if let Some(d) = gd.items_materials.get_by_key(template) {
        let val = d.base_value.max(5.0);
        return Some(ItemRecord {
            id: iid.to_string(),
            template_id: Some(template.to_owned()),
            name: Some(d.name.clone()),
            kind: Some("material".to_owned()),
            element: (!d.element.is_empty()).then(|| d.element.clone()),
            owner_id: Some(owner_id),
            qty: Some(qty),
            rarity: Some(i64::from(d.rarity)),
            value: Some(val),
            v_q0: Some(val),
            ..ItemRecord::default()
        });
    }
    if let Some(d) = gd.items_treasures.get_by_key(template) {
        let val = d.base_value.max(150.0);
        return Some(ItemRecord {
            id: iid.to_string(),
            template_id: Some(template.to_owned()),
            name: Some(d.name.clone()),
            kind: Some("treasure".to_owned()),
            owner_id: Some(owner_id),
            qty: Some(qty),
            rarity: Some(i64::from(d.rarity)),
            value: Some(val),
            v_q0: Some(val),
            ..ItemRecord::default()
        });
    }
    if let Some(d) = gd.crafting_talismans.talismans.get_by_key(template) {
        let fixed_t = d
            .fields
            .get("tier")
            .or_else(|| d.fields.get("fixed_tier"))
            .and_then(DataVal::as_i64);
        let t_tier = fixed_t.unwrap_or(tier).clamp(0, 4);
        let val =
            talisman_tier_value_gd(gd, template, t_tier, false).map_or(20.0, |v| (v.max(1)) as f64);
        let nm = if d.name.is_empty() {
            d.name_en.clone()
        } else {
            d.name.clone()
        };
        return Some(ItemRecord {
            id: iid.to_string(),
            template_id: Some(template.to_owned()),
            name: Some(nm),
            kind: Some("talisman".to_owned()),
            element: (!d.element.is_empty()).then(|| d.element.clone()),
            owner_id: Some(owner_id),
            qty: Some(qty),
            tier: Some(t_tier),
            value: Some(val),
            v_q0: Some(val),
            ..ItemRecord::default()
        });
    }
    if let Some(d) = gd.crafting_diagrams.diagrams.get_by_key(template) {
        let val = 60.0 * f64::from(d.grade.max(1));
        return Some(ItemRecord {
            id: iid.to_string(),
            template_id: Some(template.to_owned()),
            name: Some(d.name.clone()),
            kind: Some("diagram_manual".to_owned()),
            owner_id: Some(owner_id),
            qty: Some(qty),
            grade: Some(i64::from(d.grade)),
            value: Some(val),
            v_q0: Some(val),
            ..ItemRecord::default()
        });
    }
    if let Some(d) = gd.items_cong_phap.templates.get_by_key(template) {
        let val = 80.0 * f64::from(d.tier.max(1));
        return Some(ItemRecord {
            id: iid.to_string(),
            template_id: Some(template.to_owned()),
            name: Some(d.name.clone()),
            kind: Some("cong_phap".to_owned()),
            owner_id: Some(owner_id),
            qty: Some(qty),
            tier: Some(i64::from(d.tier)),
            value: Some(val),
            v_q0: Some(val),
            ..ItemRecord::default()
        });
    }
    None
}

pub(super) fn op_trigger_tribulation(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    // Match v1 `god_mode_ops.gd:2613-2618` — refuse embodied player directly.
    if host.db.ledger.player_id() == Some(pid) {
        return Err((
            "cannot_target_embodied_player",
            "Detach to Observer Mode first or undergo Heavenly Tribulation directly in mortal play."
                .to_owned(),
        ));
    }
    let Some(gd) = host.game_data.clone() else {
        return Err((
            "no_data",
            "GameData required to run tribulation.".to_owned(),
        ));
    };
    let Some(person_snap) = host.db.people.get(pid).cloned() else {
        return Err(("unknown_person", format!("Unknown person '{pid}'.")));
    };
    if person_snap.extras.get("ascended").and_then(Value::as_bool) == Some(true) {
        return Err((
            "already_ascended",
            format!("{pid} has already ascended beyond the mortal realm."),
        ));
    }
    let max_realm = gd.realms.len().saturating_sub(1) as i64;
    let realm_idx = person_snap.realm_index.max(0);
    let Some(step) = sim_combat::tribulation_rules::step_for_realm(&gd, realm_idx).or_else(|| {
        (realm_idx >= max_realm)
            .then(|| sim_combat::tribulation_rules::step_by_id(&gd, "hoa_than_to_ascension"))
            .flatten()
    }) else {
        return Err((
            "no_tribulation_step",
            format!("No tribulation defined for realm {realm_idx}."),
        ));
    };
    let (k_arc, lib_arc) = crate::views::fight::fight_compile::get_or_compile_combat_env_arc(&gd)
        .map_err(|e| ("compile_failed", e))?;
    let k = k_arc.as_ref();
    let lib = lib_arc.as_ref();
    let graphs = host.cached_compile_graphs_for(Some(&person_snap.id));
    let player_prof = crate::views::fight::fight_compile::compile_person_profile_with_env(
        &person_snap,
        &host.db,
        &gd,
        k,
        lib,
        graphs,
    )
    .map_err(|e| ("compile_failed", e))?;
    let pool = sim_combat::tribulation_rules::bosses_for_step(&gd, &step.id);
    if pool.is_empty() {
        return Err((
            "no_bosses",
            format!("No tribulation bosses for step '{}'.", step.id),
        ));
    }
    let s_abs = abs_season(host);
    let trib_id = sim_combat::tribulation_rules::compute_tribulation_id(
        host.seed as i64,
        &pid.to_string(),
        &step.id,
        s_abs,
    );
    let drawn = sim_combat::tribulation_rules::draw_waves_slotted(
        &pool,
        step.wave_count.max(1),
        trib_id,
        step.wave_slots,
    );
    let mut waves_in = Vec::with_capacity(drawn.len());
    let kb = k.clone();
    for (wi, boss) in drawn.iter().enumerate() {
        let (m_eff, _, _) = sim_combat::tribulation::effective_pool_mult(
            boss.boss_pool_mult,
            step.pool_ramp,
            wi + 1,
            step.m_cap,
        );
        let b_prof = sim_combat::tribulation_rules::compile_tribulation_boss(
            boss,
            step.to_realm_index.max(0) as usize,
            m_eff,
            &kb,
            lib,
        )
        .map_err(|e| ("boss_compile_failed", e))?;
        waves_in.push(sim_combat::tribulation::TribulationBossWave {
            boss_id: boss.id.clone(),
            profile: b_prof,
        });
    }
    let world_seed = host.seed as i64;
    let params = sim_combat::tribulation::TribulationRunParams {
        world_seed,
        tribulation_id: trib_id,
        start_vitality: person_snap.vitality.clamp(0.1, 1.0),
        rest_pulses: step.rest_pulses,
        ..sim_combat::tribulation::TribulationRunParams::default()
    };
    let run = sim_combat::tribulation::run_tribulation(&player_prof, &waves_in, &params, k);
    let mut died = false;
    let mut ascended = false;
    if run.survived {
        let is_ascension = step.is_ascension || realm_idx >= max_realm;
        if is_ascension {
            // RC14-5B-14 + T-075 + RC-W4R4-04: Realm-4 survival retires the ascended immortal
            // from the mortal realm (`alive = false`, `death_cause = "ascended"`, preserving
            // `stage`), settles purse/auctions/beasts/sect/ties cleanly, forces `ratings.state =
            // "gone"` (even if previously unrated), retires from `rating_service`, closes mortal
            // arcs, and stamps `witnessed_ascension` immediately when in Observer Mode.
            ascended = true;
            let pid_s = pid.to_string();
            let _ = npc_death(
                &mut host.db,
                &DeathRequest {
                    person_id: pid,
                    year: host.year,
                    season: host.season,
                    cause: "ascended",
                    cause_key: "ascended",
                    killer: None,
                    heir: None,
                    next_player_id: None,
                },
            );
            let _ = sim_world::ties::tie_tick::run_s8b_ties(
                &mut host.db,
                &host.ticker_rt.ties_cfg,
                s_abs,
            );
            if let Some(p) = host.db.people.get_mut(pid) {
                p.has_ledger_or_biography_milestone = Some(true);
                p.extras.insert("ascended".to_owned(), Value::Bool(true));
                p.extras
                    .insert("ascended_year".to_owned(), json!(host.year));
            }
            if let Some(rec) = host.db.ratings.get_mut(&pid_s) {
                rec.state = Some("gone".to_owned());
            } else {
                host.db.ratings.insert(
                    pid_s.clone(),
                    RatingRecord {
                        id: pid_s.clone(),
                        state: Some("gone".to_owned()),
                        realm: Some(realm_idx),
                        ..RatingRecord::default()
                    },
                );
            }
            host.session
                .rating_pending
                .panels
                .retain(|panel| panel.id != pid_s);
            host.ticker_rt.last_panel_ids.retain(|&id| id != pid);
            host.ticker_rt.rating_service.retire_person(pid);
            crate::ticker::helpers_cycles::release_possessed_npc_arcs(
                &mut host.db,
                &mut host.ticker_rt.claims,
                host.year,
                host.season,
                pid,
                Some(&gd),
            );
            if host.observer_mode {
                crate::ticker::helpers_cycles::unlock_observer_milestone_at(
                    &mut host.db,
                    "witnessed_ascension",
                    Some(host.year),
                    Some(host.season),
                    None,
                );
            }
            mark_person_divine_touched(host, pid);
            host.db.mark_hook_dirty_with_pinned(pid);
        } else {
            let dest_realm = step.to_realm_index.max(realm_idx);
            let dest_lv = sim_rules::cultivation::ladder::stage_first_level(&gd, dest_realm, 0);
            if let Some(p) = host.db.people.get_mut(pid) {
                let old_pts = sim_rules::cultivation::ladder::points_total(&gd, p.level);
                let new_lv = dest_lv.max(p.level);
                let new_pts = sim_rules::cultivation::ladder::points_total(&gd, new_lv);
                let delta_pts = new_pts.saturating_sub(old_pts).max(0);
                p.realm_index = dest_realm;
                p.stage = 0;
                p.level = new_lv;
                p.level_peak = p.level_peak.max(p.level);
                p.tu_vi = 0.0;
                p.vitality = (p.vitality - 0.15).clamp(0.1, 1.0);
                p.tree_points = Some(p.tree_points.unwrap_or(0) + delta_pts);
                if dest_realm > realm_idx {
                    // RC14-5B-24 / RC-W3R5-06: clear per-realm Sun That Never Sets cap & stale `bt_fate`.
                    p.sun_dao_tam_realm_gained = None;
                    p.bt_fate = None;
                    p.extras.shift_remove("bt_fate");
                }
                if dest_realm >= 4 {
                    p.has_ledger_or_biography_milestone = Some(true);
                }
            }
            mark_person_divine_touched(host, pid);
            let cache = std::sync::Arc::clone(&host.graph_cache);
            // RC14-5B-14: run `on_breakthrough` before `refresh_power` on survival.
            if dest_realm > realm_idx
                && let Some(g) = cache.dao_graph()
            {
                if let Some(bc) = cache.build_gen() {
                    let _ = sim_world::build_gen::generator::on_breakthrough_cached(
                        &mut host.db,
                        pid,
                        g,
                        &gd,
                        bc,
                        host.seed,
                        s_abs,
                    );
                } else {
                    let _ = sim_world::build_gen::generator::on_breakthrough(
                        &mut host.db,
                        pid,
                        g,
                        &gd,
                        host.seed,
                        s_abs,
                    );
                }
            }
            if let Some(g) = cache.dao_graph() {
                let _ = sim_world::build_gen::generator::refresh_power_with_graph(
                    &mut host.db,
                    pid,
                    g,
                    &gd,
                );
            } else {
                let _ = sim_world::build_gen::generator::refresh_power(&mut host.db, pid, &gd);
            }
            host.db.mark_hook_dirty_with_pinned(pid);
        }
    } else {
        died = true;
        let cause = format!(
            "Thiên Kiếp ({}, đợt {} — {})",
            step.name, run.fatal_wave, run.fatal_boss_id
        );
        let _ = npc_death(
            &mut host.db,
            &DeathRequest {
                person_id: pid,
                year: host.year,
                season: host.season,
                cause: &cause,
                cause_key: "tribulation",
                killer: None,
                heir: None,
                next_player_id: None,
            },
        );
        mark_person_divine_touched(host, pid);
        host.db.mark_hook_dirty_with_pinned(pid);
        let _ =
            sim_world::ties::tie_tick::run_s8b_ties(&mut host.db, &host.ticker_rt.ties_cfg, s_abs);
    }
    let outcome = if died {
        "struck down"
    } else if ascended {
        "ascended"
    } else {
        "survived"
    };
    let ev_kind = if died {
        "tribulation_death"
    } else if ascended {
        "tribulation_ascension"
    } else {
        "divine_trigger_tribulation"
    };
    let ev_data = if died {
        Some(json!({"lethal": true, "divine": true}))
    } else if ascended {
        Some(json!({"ascended": true, "divine": true}))
    } else {
        None
    };
    let p_name = display::person_label(&host.db, pid);
    log_divine_event_with_data(
        host,
        ev_kind,
        vec![pid.to_string()],
        format!(
            "Heavenly tribulation ({}, {}/{} waves) descended upon {p_name} and was {outcome}.",
            step.name, run.waves_cleared, run.wave_count
        ),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
        ev_data,
    );
    Ok(format!(
        "Heavenly Tribulation ({}) on {p_name}: {outcome} ({}/{} waves).",
        step.name, run.waves_cleared, run.wave_count
    ))
}

pub(super) fn op_grant_dao_points(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let delta = args.amount.unwrap_or(5.0);
    if !delta.is_finite() || delta.abs() > 10_000.0 {
        return Err((
            "invalid_amount",
            format!("Invalid dao points delta {delta}."),
        ));
    }
    let delta_i = delta.round() as i64;
    let next_pts = if let Some(p) = host.db.people.get_mut(pid) {
        let next = (p.tree_points.unwrap_or(0) + delta_i).max(0);
        p.tree_points = Some(next);
        next
    } else {
        return Err(("unknown_person", format!("Unknown person '{pid}'.")));
    };
    mark_person_divine_touched(host, pid);
    let p_name = display::person_label(&host.db, pid);
    Ok(format!(
        "Updated {p_name} Dao points to {next_pts} ({delta_i:+})."
    ))
}

pub(super) fn op_grant_mastery_points(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let delta = args.amount.unwrap_or(1.0);
    if !delta.is_finite() || delta.abs() > 100.0 {
        return Err((
            "invalid_amount",
            format!("Invalid mastery points delta {delta}."),
        ));
    }
    let delta_i = delta.round() as i64;
    let next_pts = if let Some(p) = host.db.people.get_mut(pid) {
        let cur = p
            .bonus_mastery_points
            .or_else(|| p.extras.get("bonus_mastery_points").and_then(Value::as_i64))
            .unwrap_or(0);
        let next = (cur + delta_i).max(0);
        p.bonus_mastery_points = Some(next);
        p.extras
            .insert("bonus_mastery_points".to_owned(), json!(next));
        next
    } else {
        return Err(("unknown_person", format!("Unknown person '{pid}'.")));
    };
    mark_person_divine_touched(host, pid);
    let p_name = display::person_label(&host.db, pid);
    Ok(format!(
        "Updated {p_name} mastery points to {next_pts} ({delta_i:+})."
    ))
}

pub(super) fn op_restore_vitality(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    if let Some(p) = host.db.people.get_mut(pid) {
        p.vitality = 1.0;
        p.dan_doc = (p.dan_doc - 25.0).max(0.0);
        p.tam_ma = (p.tam_ma - 20.0).max(0.0);
    }
    mark_person_divine_touched(host, pid);
    let p_name = display::person_label(&host.db, pid);
    log_divine_event(
        host,
        "divine_restore_vitality",
        vec![pid.to_string()],
        format!("Divine grace restored full vitality to {p_name}."),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("Restored full vitality to {p_name}."))
}

pub(super) fn op_adjust_lifespan(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let delta = args.amount.unwrap_or(20.0);
    if !delta.is_finite() || delta.abs() > 2_000.0 {
        return Err(("invalid_amount", format!("Invalid lifespan delta {delta}.")));
    }
    let next_bonus = if let Some(p) = host.db.people.get_mut(pid) {
        let next = (p.lifespan_bonus + delta).clamp(-500.0, 2_000.0);
        p.lifespan_bonus = next;
        next
    } else {
        0.0
    };
    mark_person_divine_touched(host, pid);
    let p_name = display::person_label(&host.db, pid);
    log_divine_event(
        host,
        "divine_adjust_lifespan",
        vec![pid.to_string()],
        format!(
            "Divine decree shifted lifespan of {p_name} by {delta:+.0}y (bonus {next_bonus:+.0}y)."
        ),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!("Adjusted {p_name} lifespan by {delta:+.0}y."))
}

pub(super) fn op_edit_trait(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<String, (&'static str, String)> {
    let pid = parse_living_person(host, args.target_id)?;
    let trait_id = args.text.map(str::trim).unwrap_or("");
    let trait_cat = if trait_id.is_empty() || trait_id.starts_with("__") {
        None
    } else {
        host.game_data.as_deref().and_then(|gd| {
            gd.traits
                .get_by_key(trait_id)
                .or_else(|| {
                    gd.traits
                        .iter()
                        .find(|(_, _, td)| td.id == trait_id)
                        .map(|(_, _, td)| td)
                })
                .map(|td| td.category.clone())
        })
    };
    let Some(category) = trait_cat else {
        return Err(("unknown_trait", format!("Unknown trait '{trait_id}'.")));
    };
    let add = args.flag.unwrap_or(true);
    // Union of `traits_meta.opposed_v2` groups and per-trait `TraitDef.opposed` (`RC15-5B-03`).
    let opposed: Vec<String> = if add {
        host.game_data.as_deref().map_or_else(Vec::new, |gd| {
            crate::ticker::gd_bridge::trait_conflict_map(gd)
                .remove(trait_id)
                .map(|s| s.into_iter().collect())
                .unwrap_or_default()
        })
    } else {
        Vec::new()
    };
    let abs_s = abs_season(host);
    if let Some(p) = host.db.people.get_mut(pid) {
        let nt = p.npc_traits.get_or_insert_with(NpcTraitsRecord::default);
        if add {
            for opp in &opposed {
                crate::ticker::helpers_state::remove_trait_everywhere(nt, opp);
                p.traits.retain(|v| v.as_str() != Some(opp.as_str()));
            }
            crate::ticker::helpers_state::remove_trait_everywhere(nt, trait_id);
            let tid = trait_id.to_owned();
            match category.as_str() {
                "callings" | "calling" => nt.calling = Some(tid),
                "upbringing" => nt.upbringing = Some(tid),
                "lifestyle" => nt.lifestyle = Some(tid),
                "fate" => nt.fate.push(tid),
                "path" => nt.path.push(tid),
                "health" => nt.health.push(tid),
                "talent" => nt.talent.push(TalentTraitRecord { id: tid, tier: 1 }),
                "gained" => nt.gained.push(GainedTraitRecord {
                    id: tid,
                    expires: -1,
                    target: String::new(),
                    authored: false,
                }),
                "coping" => {
                    nt.coping = Some(CopingTraitRecord {
                        id: tid,
                        expires: -1,
                        refreshes: 0,
                        hardened: false,
                    });
                }
                _ => nt.personality.push(tid),
            }
        } else {
            crate::ticker::helpers_state::remove_trait_everywhere(nt, trait_id);
            p.traits.retain(|v| v.as_str() != Some(trait_id));
        }
    }
    if matches!(category.as_str(), "gained" | "coping") || !opposed.is_empty() {
        let gd = host.game_data.clone();
        let _ =
            sim_world::build_gen::sync_natal_pause_with_gd(&mut host.db, gd.as_deref(), pid, abs_s);
    }
    mark_person_divine_touched(host, pid);
    if let Some(gd) = host.game_data.clone() {
        refresh_person_power(host, pid, &gd);
    }
    host.db.mark_hook_dirty(pid);
    let p_name = display::person_label(&host.db, pid);
    let t_name = display::trait_label(
        host.game_data.as_deref(),
        trait_id,
        crate::views::Lang::of(&host.settings.locale),
    );
    log_divine_event(
        host,
        "divine_edit_trait",
        vec![pid.to_string()],
        format!(
            "Divine decree {} trait {t_name} on {p_name}.",
            if add { "bestowed" } else { "removed" }
        ),
        host.db.people.get(pid).and_then(|p| p.location_id.clone()),
    );
    Ok(format!(
        "{} trait {t_name} on {p_name}.",
        if add { "Bestowed" } else { "Removed" }
    ))
}
