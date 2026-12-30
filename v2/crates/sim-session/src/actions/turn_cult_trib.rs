//! Tribulation execution and ascension orchestration for `turn_cult`.

#[path = "turn_cult_trib_results.rs"]
mod results;

use serde_json::{Value, json};
use sim_api::Reply;
use sim_combat::compiler::{
    apply_diagram_payload_to_profile, compile_build_json, compile_sim_build_json,
};
use sim_combat::tribulation::{
    TalismanSettleInput, TribulationBossWave, TribulationRunParams,
    effective_pool_mult_with_sanctuary, run_tribulation_arc, run_tribulation_arc_with_diagram,
    settle_talismans,
};
use sim_combat::tribulation_rules::{
    TribulationStepConfig, bosses_for_step, compile_tribulation_boss,
    compute_tribulation_id_with_setup, draw_waves_slotted, reward_choices_from_bosses,
    sanctuary_bonus_rest_pulses, step_by_id,
};
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, GameData, PersonRecord};

use super::turn_cult_death::end_player_life;
use super::turn_cult_equip::{clear_exhausted_prep_slot, resolve_fight_prep_slot};
use super::{PavilionQuote, is_item_available, pay_pavilion_fee, tinh_that_pavilion_quote};
use crate::actions::combat_settle::{apply_combat_life_cost, has_slotted_shield_ward};
use crate::actions::story::has_real_pending_event;
use crate::actions::{ActionCtx, ack, err, parse_item_id};
use crate::views::fight::{
    CompileGraphs, FightCompileContext, get_or_compile_combat_env_arc,
    person_to_sim_build_full_with_ctx,
};
use crate::views::resolve_person_id;

/// Oracle `tribulation_rules.gd::setup_hash` (Rule 4, AC-TK-17/21, `RC16-5A-13`): FNV-1a 32-bit
/// hash of the compiled profile's stats PLUS `arts`, `wards`, `purity`, `diagram`, `effects`, and `prep`.
fn setup_hash(
    prof: &sim_combat::types::profile::Profile,
    build_json: &Value,
    diag_pay: Option<&Value>,
    prep: &str,
) -> i64 {
    let res: Vec<String> = prof.resist.iter().map(|r| format!("{r:.6}")).collect();
    let j = |key: &str| {
        build_json
            .get(key)
            .map(Value::to_string)
            .unwrap_or_default()
    };
    let diag_s = diag_pay.map(Value::to_string).unwrap_or_default();
    let text = format!(
        "r={};sm={:.6};m={:.6};nb={:.6};nq={:.6}|w={:.6},{:.6},{:.6},{:.6};b={:.6},{:.6},{:.6},{:.6}|c={:.6},{:.6},{:.6},{:.6};rg={:.6},{:.6},{:.6},{:.6},{:.6}|res={}|arts={}|wards={}|purity={}|te={}|tr={}|pc={}|diag={diag_s}|prep={prep}",
        prof.realm,
        prof.stage_mult,
        prof.m,
        prof.n_body,
        prof.n_qi,
        prof.ward_pts,
        prof.ward_layer,
        prof.drain,
        prof.block,
        prof.body_pts,
        prof.body_block,
        prof.bs_mult,
        prof.body_shield,
        prof.crit,
        prof.crit_mult,
        prof.evade,
        prof.acc,
        prof.regen_bonus,
        prof.hregen,
        prof.healing,
        prof.cost_red,
        prof.reserved,
        res.join(","),
        j("arts"),
        j("wards"),
        j("purity"),
        j("tech_effects"),
        j("tree_effects"),
        j("prep_choices"),
    );
    let mut h: u32 = 0x811c_9dc5;
    for b in text.bytes() {
        h ^= u32::from(b);
        h = h.wrapping_mul(0x0100_0193);
    }
    i64::from(h)
}

fn has_held_effect(person: &PersonRecord, ctx: &ActionCtx<'_>, target: &str) -> bool {
    let matches_target = |ef: &str| sim_rules::dao::base_effect_name(ef) == target;
    if let Some(g) = ctx.dao_graph
        && g.held_effects(&person.tree_nodes)
            .iter()
            .any(|ef| matches_target(ef))
    {
        return true;
    }
    if let Some(mi) = ctx.mastery_idx {
        let mut active: sim_core::OrdMap<u32, String> = sim_core::OrdMap::new();
        if let Some(m) = person.dao_do_masteries.as_ref().and_then(Value::as_object) {
            for (k, v) in m {
                if let (Ok(cid), Some(mid)) = (k.parse::<u32>(), v.as_str()) {
                    active.insert(cid, mid.to_owned());
                }
            }
        }
        if mi.held_effects(&active).iter().any(|ef| matches_target(ef)) {
            return true;
        }
    }
    if let Some(wc) = ctx.way_catalog {
        let wstate = crate::views::dao::way_state_from_person(person, ctx.db);
        if sim_rules::dao::way::held_effects(wc, &wstate)
            .iter()
            .any(|ef| matches_target(ef))
        {
            return true;
        }
    }
    false
}

pub(super) fn run_tribulation_step(
    pid: PersonId,
    person: &PersonRecord,
    step: &TribulationStepConfig,
    gd: &GameData,
    set_pending_reward: bool,
    prepaid_sanctuary: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Result<bool, (&'static str, String)> {
    let pool = bosses_for_step(gd, &step.id);
    let pav = person
        .location_id
        .as_deref()
        .map_or(PavilionQuote::inactive(), |loc| {
            tinh_that_pavilion_quote(gd, ctx.db, person, loc)
        });
    let player_holder = ctx.holder_of(pid);
    // RC5A-P1-16: apply sanctuary mitigation ONLY when fee is already paid, owner-exempt, or affordable & collected.
    // RC15-5A-15: ordinary realm tribulations pass `Some(false)` (sanctuary is Ascension-only).
    let (sanctuary_active, charge_sanctuary_here) = match prepaid_sanctuary {
        Some(already_active) => (already_active && pav.active, false),
        None => {
            let affordable = pav.active
                && (pav.fee_lt <= 0.0 || ctx.db.ledger.balance(&player_holder) >= pav.fee_lt);
            (affordable, affordable && pav.fee_lt > 0.0)
        }
    };
    // RC15-5A-32: debit the sanctuary fee BEFORE compiling so formation-lay affordability is
    // judged against the post-fee purse; refunded on any compile failure below.
    let sanctuary_paid = if charge_sanctuary_here {
        pay_pavilion_fee(ctx.db, &player_holder, pav.fee_lt, pav.holding_sect)
    } else {
        None
    };
    let refund = |ctx: &mut ActionCtx<'_>| {
        if let Some((paid, sect_opt)) = sanctuary_paid {
            super::refund_pavilion_fee(ctx.db, &player_holder, paid, sect_opt);
        }
    };
    let (k, lib) = match get_or_compile_combat_env_arc(gd) {
        Ok(env) => env,
        Err(e) => {
            refund(ctx);
            return Err(("tribulation_compile_failed", e));
        }
    };
    // RC15-5A-13 / RC16-5A-13 / RC16-5A-34 (`IC-W16-M1-11`): tribulations force `FORESEEN`,
    // exclude belt pills, and extract `diagram` payload BEFORE base compilation so Wave 2+
    // re-evaluates `adj_mod` and `phu_bao.gate_conds` cleanly against live remaining stock!
    let caps_p = sim_rules::dao::person_capabilities(person);
    if caps_p.contains(&16) && caps_p.contains(&17) {
        refund(ctx);
        return Err((
            "tribulation_compile_failed",
            "Capabilities #16 and #17 are mutually exclusive.".to_owned(),
        ));
    }
    let compile_graphs = CompileGraphs {
        dao_graph: ctx.dao_graph,
        mastery_idx: ctx.mastery_idx,
        way_catalog: ctx.way_catalog,
        ..CompileGraphs::default()
    };
    let mut build_json = person_to_sim_build_full_with_ctx(
        person,
        ctx.db,
        gd,
        compile_graphs,
        FightCompileContext {
            situation: Some("foreseen"),
            exclude_belt_pills: true,
            prep_preset_override: Some("foreseen"),
            ..FightCompileContext::default()
        },
    );
    let diag_pay = build_json.as_object_mut().and_then(|o| o.remove("diagram"));
    let player_base = if gd.combat_arts.is_empty() {
        match compile_sim_build_json(&k, &build_json) {
            Ok(p) => p,
            Err(e) => {
                refund(ctx);
                return Err(("tribulation_compile_failed", e));
            }
        }
    } else {
        match compile_build_json(&k, &lib, &build_json) {
            Ok(p) => p,
            Err(e) => {
                refund(ctx);
                return Err(("tribulation_compile_failed", e));
            }
        }
    };
    let mut hash_prof = player_base.clone();
    if let Some(ref dp) = diag_pay {
        let _ = apply_diagram_payload_to_profile(&k, &lib, &mut hash_prof, dp);
    }
    let prep_key = person
        .diagram_preset_foreseen
        .as_ref()
        .map(|d| {
            format!(
                "{}/{}",
                d.offense_talisman.as_deref().unwrap_or(""),
                d.defense_talisman.as_deref().unwrap_or("")
            )
        })
        .unwrap_or_default();
    let setup_h = person
        .extras
        .get("fight_prep")
        .and_then(|fp| fp.get("setup_h"))
        .and_then(Value::as_i64)
        .unwrap_or_else(|| setup_hash(&hash_prof, &build_json, diag_pay.as_ref(), &prep_key));
    let tk_id = compute_tribulation_id_with_setup(
        ctx.seed as i64,
        &person.id,
        &step.id,
        ctx.abs_season(),
        setup_h,
    );
    let drawn = draw_waves_slotted(&pool, step.wave_count, tk_id, step.wave_slots);
    if drawn.is_empty() {
        refund(ctx);
        return Err((
            "tribulation_compile_failed",
            format!("No bosses available for '{}'.", step.id),
        ));
    }
    let sheet = crate::views::fight::fight_compile::build_full_sheet(
        person,
        ctx.db,
        gd,
        CompileGraphs {
            dao_graph: ctx.dao_graph,
            mastery_idx: ctx.mastery_idx,
            way_catalog: ctx.way_catalog,
            ..CompileGraphs::default()
        },
    );
    let sanctuary_prep_mult = if sanctuary_active {
        (1.0 + (1.0 - pav.backlash_mult)).clamp(1.0, 1.5)
    } else {
        1.0
    };
    let sanctuary_m_eff_floor = gd
        .tribulation_rules
        .config
        .get("sanctuary_m_eff_floor")
        .and_then(DataVal::as_f64)
        .unwrap_or(step.sanctuary_m_eff_floor);
    let mut waves = Vec::with_capacity(drawn.len());
    let mut wave_raw_m_eff = Vec::with_capacity(drawn.len());
    let mut wave_meta = Vec::with_capacity(drawn.len());
    for (idx, bdef) in drawn.iter().enumerate() {
        let (raw_m, _, _) = sim_combat::tribulation::effective_pool_mult(
            bdef.boss_pool_mult,
            step.pool_ramp,
            idx + 1,
            step.m_cap,
        );
        wave_raw_m_eff.push(raw_m);
        let (m_eff, m_capped, _) = effective_pool_mult_with_sanctuary(
            bdef.boss_pool_mult,
            step.pool_ramp,
            idx + 1,
            step.m_cap,
            sanctuary_prep_mult,
            sanctuary_m_eff_floor,
        );
        wave_meta.push((m_eff, m_capped));
        let kb = (*k).clone();
        let bp = match compile_tribulation_boss(
            bdef,
            step.to_realm_index.max(0) as usize,
            m_eff,
            &kb,
            &lib,
        ) {
            Ok(bp) => bp,
            Err(e) => {
                refund(ctx);
                return Err(("tribulation_compile_failed", e));
            }
        };
        waves.push(TribulationBossWave {
            boss_id: bdef.id.clone(),
            profile: bp,
        });
    }
    if waves.len() != drawn.len() {
        refund(ctx);
        return Err((
            "tribulation_compile_failed",
            "Failed to compile all tribulation waves.".to_owned(),
        ));
    }

    // Commit point: charge formation lay fuel AFTER profile + boss waves compile cleanly.
    // RC15-5A-68 / RC16-5A-34: `diagram_always` is a StatSheet FLAG; validate Rule 9a occupancy/reserve.
    let has_diagram_always = sheet.has_flag("diagram_always");
    let _ = crate::actions::observer::charge_formation_lay_fuel_with_sheet(
        ctx.db,
        gd,
        pid,
        false,
        has_diagram_always,
        Some(&sheet),
    );

    // RC14-5A-17 (`IC-W14-M1-05`): Key per-tier talisman stock strictly by `tal:<tpl>:t<tier>`
    // so Tier-0 stacks can never replenish slotted Tier-4 talismans across waves.
    let mut stock: sim_core::OrdMap<String, i32> = sim_core::OrdMap::new();
    let mut run_remaining: sim_core::OrdMap<String, i32> = sim_core::OrdMap::new();
    let p_str = pid.to_string();
    // RC5A-P1-16: align foreseen Phù Bảo armed/latch semantics strictly with `fight_compile_phu_bao.rs`.
    let mut pb_item_opt: Option<(ItemId, i32)> = None;
    if let Some(pb_slot) = person.slotted_phu_bao.as_ref().and_then(Value::as_object)
        && let Some(pb_id_str) = pb_slot
            .get("item_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        && let Some(pb_iid) = parse_item_id(pb_id_str)
        && let Some(pb_it) = ctx.db.items.get(pb_iid)
        && is_item_available(pb_it, &p_str)
        && pb_it.is_phu_bao == Some(true)
    {
        let safety_latch = person
            .extras
            .get("phu_bao_safety_latch")
            .and_then(Value::as_bool)
            .unwrap_or(true);
        let explicit_armed = person
            .extras
            .get("phu_bao_armed")
            .or_else(|| pb_slot.get("armed"))
            .and_then(Value::as_bool);
        let armed = explicit_armed.unwrap_or(!safety_latch);
        let ch = pb_it.charges.unwrap_or(0.0).max(0.0) as i32;
        if armed && ch > 0 {
            pb_item_opt = Some((pb_iid, ch));
        }
    }
    for &iid in ctx.db.items_by_owner(&p_str) {
        let Some(it) = ctx.db.items.get(iid) else {
            continue;
        };
        if !is_item_available(it, &p_str) {
            continue;
        }
        if it.is_phu_bao != Some(true) && it.kind.as_deref().is_some_and(|k| k.contains("talisman"))
        {
            let tpl = crate::actions::item_template_id(it);
            if tpl.is_empty() {
                continue;
            }
            let tier = it.tier.unwrap_or(0).max(0);
            let q = it.qty.unwrap_or(1.0).max(0.0) as i32;
            if q > 0 {
                let tier_key = format!("tal:{tpl}:t{tier}");
                let prev = run_remaining.get(&tier_key).copied().unwrap_or(0);
                let next_q = prev.saturating_add(q);
                run_remaining.insert(tier_key.clone(), next_q);
                stock.insert(tier_key, next_q);
            }
        }
    }

    // RC5A-P1-16: compute `sanctuary_bonus_rest_pulses` from config & `sanctuary_prep_mult`.
    let rest_scale = gd
        .tribulation_rules
        .config
        .get("sanctuary_rest_pulse_scale")
        .and_then(DataVal::as_f64)
        .unwrap_or(step.sanctuary_rest_pulse_scale);
    let computed_bonus_pulses = sanctuary_bonus_rest_pulses(sanctuary_prep_mult, rest_scale);
    let bonus_rest_pulses = if sanctuary_active {
        person
            .extras
            .get("sanctuary_bonus_rest_pulses")
            .or_else(|| person.extras.get("tribulation_bonus_rest_pulses"))
            .and_then(Value::as_u64)
            .map_or(computed_bonus_pulses, |v| {
                (v as usize).max(computed_bonus_pulses)
            })
    } else {
        0
    };

    // RC5A-P1-16: compute `fight_stock_cap` from sheet `talisman_stock` (+ World in a Sleeve).
    let extra_stock = i64::from(has_held_effect(person, ctx, "World in a Sleeve"));
    let fight_stock_cap = (sim_rules::crafting::talismans::fight_stock_cap(Some(&sheet), gd)
        + extra_stock)
        .clamp(1, i64::from(i32::MAX)) as i32;

    let pb_charges_init = pb_item_opt.map_or(0, |(_, c)| c);
    let pb_armed = pb_item_opt.is_some();
    let keep_half_k = gd
        .crafting_talismans
        .config
        .get("keep_half_k")
        .and_then(DataVal::as_f64)
        .unwrap_or(100.0);

    // RC15-5A-52: settle fight-prep talismans from the SAME `"foreseen"` preset used to compile.
    let active_preset = "foreseen".to_owned();
    let has_ward = has_slotted_shield_ward(person, ctx.db, gd);
    let off_resolved = resolve_fight_prep_slot(person, &active_preset, ctx.db, gd, true, has_ward);
    let def_resolved = resolve_fight_prep_slot(person, &active_preset, ctx.db, gd, false, has_ward);
    let off_iid = off_resolved.as_ref().and_then(|(_, id)| *id);
    let def_iid = def_resolved.as_ref().and_then(|(_, id)| *id);
    let offense_prep = off_resolved.map(|(u, _)| u);
    let defense_prep = def_resolved.map(|(u, _)| u);

    let run_params = TribulationRunParams {
        world_seed: ctx.seed as i64,
        tribulation_id: tk_id,
        start_vitality: person.vitality,
        rest_pulses: step.rest_pulses,
        bonus_rest_pulses,
        sanctuary_prep_mult,
        sanctuary_m_eff_floor,
        wave_raw_m_eff,
        sanctuary_already_applied: true,
        fight_stock_cap,
        pb_armed,
        run_pb_charges: pb_charges_init,
        stock,
        run_remaining,
        log_enabled: crate::views::fight::fight_sample_spar::is_recording_trib_playbacks(),
        ..TribulationRunParams::default()
    };
    let tk_res = if let Some(ref dp) = diag_pay {
        run_tribulation_arc_with_diagram(&player_base, &waves, &run_params, &k, |wave_player, _| {
            let _ = apply_diagram_payload_to_profile(&k, &lib, wave_player, dp);
        })
    } else {
        run_tribulation_arc(&player_base, &waves, &run_params, &k)
    };
    // RC16-5A-13 (`combat_service.gd:158-167`): apply total BurnLife `life_cost_years` across waves.
    let total_life_cost: f64 = tk_res
        .waves
        .iter()
        .map(|w| w.result.a_end.life_cost_years.max(0.0))
        .sum();
    apply_combat_life_cost(ctx.db, pid, total_life_cost);
    let settle_plan = settle_talismans(&TalismanSettleInput {
        world_seed: ctx.seed as i64,
        tribulation_id: tk_id,
        talisman_keep_pct: sheet.total("talisman_keep_pct").max(0.0),
        keep_half_k,
        phu_bao_charges_initial: if pb_armed { pb_charges_init } else { -1 },
        phu_bao_charges_used: tk_res.phu_bao_charges_used,
        offense_prep,
        defense_prep,
        slotted_combat: tk_res.slotted_talisman_usages.clone(),
        legacy_stock: tk_res.legacy_spent_stock.clone(),
    });
    // RC5A-P1-16 (`IC-20`): `settle_talismans` returns `phu_bao_charges_left == -1` when `pb_used == 0`.
    // When burned (0 charges left), unslot `slotted_phu_bao` and remove the burned Phù Bảo item.
    if let Some((pb_iid, _)) = pb_item_opt
        && settle_plan.phu_bao_charges_used > 0
        && settle_plan.phu_bao_charges_left >= 0
    {
        if settle_plan.phu_bao_burned || settle_plan.phu_bao_charges_left <= 0 {
            let _ = ctx.db.remove_item(pb_iid);
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.slotted_phu_bao = None;
            }
        } else if let Some(it) = ctx.db.items.get_mut(pb_iid) {
            it.charges = Some(f64::from(settle_plan.phu_bao_charges_left));
        }
    }
    for ded in &settle_plan.deductions {
        let mut rem = ded.deducted.max(0) as f64;
        let preferred = match ded.source {
            "offense_prep" => off_iid,
            "defense_prep" => def_iid,
            _ => None,
        };
        let mut ids: Vec<ItemId> = Vec::new();
        if let Some(piid) = preferred {
            ids.push(piid);
        }
        for &iid in ctx.db.items_by_owner(&p_str) {
            if !ids.contains(&iid) {
                ids.push(iid);
            }
        }
        for iid in ids {
            if rem <= 1e-6 {
                break;
            }
            let matches = ctx.db.items.get(iid).is_some_and(|it| {
                is_item_available(it, &p_str)
                    && it.is_phu_bao != Some(true)
                    && it.kind.as_deref().is_some_and(|k| k.contains("talisman"))
                    && crate::actions::item_template_id(it) == ded.template.as_str()
                    && (ded.tier < 0 || it.tier.unwrap_or(0) as i32 == ded.tier)
            });
            if !matches {
                continue;
            }
            let q = ctx.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0);
            if q <= rem + 1e-6 {
                let _ = ctx.db.remove_item(iid);
                rem -= q;
            } else if let Some(it) = ctx.db.items.get_mut(iid) {
                it.qty = Some(q - rem);
                rem = 0.0;
            }
        }
    }
    clear_exhausted_prep_slot(ctx.db, pid, &active_preset, true);
    clear_exhausted_prep_slot(ctx.db, pid, &active_preset, false);

    // RC14-5A-45 (`IC-W14-M1-05`): Persist `end_meters` into `person.fight_meters` and apply
    // F6 companion injury / swarm attrition outcomes (`beast_keeper.gd:2296`).
    if !tk_res.end_meters.is_empty()
        && let Some(p) = ctx.db.people.get_mut(pid)
    {
        let mut fm = p
            .fight_meters
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        for (mk, mv) in tk_res.end_meters.iter() {
            if mv.is_finite() {
                fm.insert(mk.clone(), json!(mv));
            }
        }
        p.fight_meters = Some(Value::Object(fm));
    }
    let end_hp_frac = tk_res
        .waves
        .last()
        .map_or(if tk_res.survived { 1.0 } else { 0.0 }, |w| {
            if w.health_max > 0.0 {
                (w.health_end / w.health_max).clamp(0.0, 1.0)
            } else {
                0.0
            }
        });
    super::turn_cult_rewards::apply_tribulation_companion_outcomes(
        &super::turn_cult_rewards::TribCompanionOutcomeArgs {
            gd,
            pid,
            sheet: &sheet,
            game_seed: ctx.seed as i64,
            tk_id,
            survived: tk_res.survived,
            end_hp_frac,
        },
        ctx.db,
    );

    let summary = results::build_summary_and_record_playbacks(results::TribResultBuildArgs {
        tk_id,
        person,
        step,
        drawn: &drawn,
        waves: &waves,
        wave_meta: &wave_meta,
        player_prof: &hash_prof,
        tk_res: &tk_res,
        k: &k,
        db: ctx.db,
        gd,
        sanctuary_prep_mult,
        bonus_rest_pulses,
        fight_stock_cap,
        ironman_lethal: crate::views::lifecycle::lifecycle_achievements::lifecycle_one_life::is_ironman_one_life_intact(
            person,
            ctx.session,
            ctx.db,
        ),
        lang: crate::views::Lang::of(ctx.locale),
    });
    if !tk_res.survived {
        if let Some(p) = ctx.db.people.get_mut(pid) {
            p.extras
                .insert("last_tribulation_result".to_owned(), summary);
        }
        let boss_name = drawn
            .iter()
            .find(|b| b.id == tk_res.fatal_boss_id)
            .map_or(tk_res.fatal_boss_id.as_str(), |b| b.name.as_str());
        let cause = format!(
            "Thiên Kiếp ({}, đợt {} — {boss_name})",
            step.name, tk_res.fatal_wave
        );
        end_player_life(
            ctx,
            pid,
            cause,
            Some(&tk_res.fatal_boss_id),
            "player_tribulation_failed",
            false,
        );
        return Ok(false);
    }
    if set_pending_reward {
        let choices = reward_choices_from_bosses(&drawn);
        if choices.is_empty() {
            ctx.session.pending_tribulation_reward = Value::Null;
        } else {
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
        }
    } else {
        ctx.session.pending_tribulation_reward = Value::Null;
        // RC14-5A-45: Escrow up to 2 distinct highest-wave Ascension rewards as heirlooms in Continue mode
        // (`game_session.gd:9208-9254`, read by `sim-story/src/succession/estate.rs:103`).
        if step.id == "hoa_than_to_ascension" && ctx.session.playthrough_mode == "continue" {
            super::turn_cult_rewards::escrow_ascension_victory_rewards(pid, &drawn, ctx);
        }
    }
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
        // RC15-5A-53: one-shot marker so the host raises `on_tribulation_end`.
        p.extras
            .insert("tribulation_completed".to_owned(), Value::Bool(true));
        let ms = p.player_milestones.get_or_insert_with(|| json!({}));
        if let Some(mobj) = ms.as_object_mut() {
            mobj.insert("player_tribulation_survived".to_owned(), Value::Bool(true));
        }
    }
    crate::actions::combat_settle_life::grant_tribulation_calamity_marks(
        ctx.db,
        pid,
        sheet.held_effects(),
    );
    Ok(true)
}

pub(super) fn attempt_ascension_inner(ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    if has_real_pending_event(&ctx.session.pending_event) {
        return err("event_waiting", crate::actions::guards::EVENT_WAITING_MSG);
    }
    let Some(gd) = ctx.game_data else {
        return err("game_data_not_loaded", "ascension requires GameData");
    };
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    if person.extras.get("ascended").and_then(Value::as_bool) == Some(true) {
        return err("already_ascended", "You have already ascended.");
    }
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
    if !ctx.session.tribulation_enabled
        || !sim_combat::tribulation_rules::is_tribulation_enabled(gd)
    {
        end_player_life(
            ctx,
            pid,
            "Ascended peacefully beyond the mortal realm.".to_owned(),
            None,
            "player_ascended",
            true,
        );
        return ack(
            "attempt_ascension",
            "Ascended beyond the mortal realm!".to_owned(),
        );
    }
    match run_tribulation_step(pid, &person, &step, gd, false, None, ctx) {
        Ok(true) => {
            end_player_life(
                ctx,
                pid,
                "Ascended through the Heavenly Tribulation!".to_owned(),
                None,
                "player_ascended",
                true,
            );
            ack(
                "attempt_ascension",
                "Ascension tribulation survived! You have ascended.".to_owned(),
            )
        }
        Ok(false) => ack(
            "attempt_ascension",
            "Ascension tribulation claimed your life.".to_owned(),
        ),
        Err((code, msg)) => err(code, msg),
    }
}
