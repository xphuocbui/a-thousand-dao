//! Great breakthrough attempt handler split from `turn_cult.rs`.
//!
//! Enforces `IC-12` single-apply `pha_canh` breakthrough talisman (`RC5A-P0-02`),
//! Capabilities #22/#23 (`RC5A-P1-15`), `tinh_that` pavilion sect payment & rollback
//! refund (`RC5A-P1-25`), and real pending-event gating (`RC5A-P1-04`).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_combat::tribulation_rules::{is_tribulation_enabled, step_for_realm};
use sim_core::{ItemId, PersonId, SectId};
use sim_data::{DataVal, PersonRecord};
use sim_rules::character::rules::lifespan_max;
use sim_rules::cultivation::attempt::{
    AttemptOptions, DEATH_CAUSE_QI_DEVIATION, bare_attempt_left, burn_cost, enter_next_realm,
    guard_success, q_desperate, q_retry, resolve_attempt,
};
use sim_rules::cultivation::ladder::at_bottleneck;
use sim_rules::cultivation::rules::{
    breakthrough_chance, breakthrough_talisman_bonus, failure_insight, gate_factor,
};
use sim_rules::dao::{capability_param_f64, person_capabilities};

use super::turn_cult_death::end_player_life;
use super::turn_cult_trib::run_tribulation_step;
use super::{
    PavilionQuote, auto_pick_breakthrough_pill, breakthrough_protector, check_realm_condition,
    consume_one_item, find_pha_canh_talisman, is_item_available, is_valid_pha_canh,
    pay_pavilion_fee, refund_pavilion_fee, tinh_that_pavilion_quote,
};
use crate::actions::story::has_real_pending_event;
use crate::actions::{ActionCtx, ack, err, parse_item_id};
use crate::views::resolve_person_id;

fn cap_used_has(person: &PersonRecord, key: &str) -> bool {
    person
        .cap_used
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|m| m.get(key))
        .and_then(Value::as_bool)
        == Some(true)
}

fn mark_cap_used(person: &mut PersonRecord, key: &str) {
    let obj = person.cap_used.get_or_insert_with(|| json!({}));
    if let Some(m) = obj.as_object_mut() {
        m.insert(key.to_owned(), Value::Bool(true));
    }
}

fn clear_armed_breakthrough_talisman(person: &mut PersonRecord) {
    person.extras.shift_remove("utility_talisman:breakthrough");
    person
        .extras
        .shift_remove("utility_talisman_item:breakthrough");
}

fn resolve_breakthrough_talisman(
    pid: PersonId,
    person: &PersonRecord,
    pill_rank: i64,
    use_talisman: bool,
    tal_used: bool,
    ctx: &ActionCtx<'_>,
) -> Option<ItemId> {
    if pill_rank < 0 || tal_used {
        return None;
    }
    let armed_flag = person
        .extras
        .get("utility_talisman:breakthrough")
        .and_then(Value::as_bool)
        == Some(true);
    if !use_talisman && !armed_flag {
        return None;
    }
    let p_str = pid.to_string();
    let armed_raw = person
        .extras
        .get("utility_talisman_item:breakthrough")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty());
    if let Some(raw) = armed_raw {
        if let Some(iid) = parse_item_id(raw)
            && ctx
                .db
                .items
                .get(iid)
                .is_some_and(|it| is_valid_pha_canh(it, &p_str))
        {
            return Some(iid);
        }
        // Explicitly armed item is invalid/unowned/exhausted: only fall back if caller asked `use_talisman`.
        if !use_talisman {
            return None;
        }
    }
    find_pha_canh_talisman(pid, ctx)
}

/// Attempts a breakthrough without the Cap #23 burn-life opt-in (legacy entrypoint).
pub fn attempt_breakthrough(
    pill_item_id: Option<&str>,
    use_talisman: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    attempt_breakthrough_with(pill_item_id, use_talisman, false, ctx)
}

/// Attempts a breakthrough; `burn_life` opts into the Cap #23 retry (`IC-W15-M1-C02A`).
pub fn attempt_breakthrough_with(
    pill_item_id: Option<&str>,
    use_talisman: bool,
    burn_life: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    attempt_breakthrough_ex(pill_item_id, use_talisman, burn_life, None, ctx)
}

/// Attempts a breakthrough with explicit `confirm_bare` acknowledgment (`IC-W16-M1-01`, `RC16-5A-08`).
pub fn attempt_breakthrough_ex(
    pill_item_id: Option<&str>,
    use_talisman: bool,
    burn_life: bool,
    confirm_bare: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    if has_real_pending_event(&ctx.session.pending_event) {
        return err("event_waiting", crate::actions::guards::EVENT_WAITING_MSG);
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
    let sheet = crate::views::fight::fight_compile::build_full_sheet(
        &person,
        ctx.db,
        gd,
        crate::views::fight::fight_compile::CompileGraphs {
            dao_graph: ctx.dao_graph,
            mastery_idx: ctx.mastery_idx,
            way_catalog: ctx.way_catalog,
            ..crate::views::fight::fight_compile::CompileGraphs::default()
        },
    );
    // RC15-5A-48: the condition reads the full stacked density, not just land and arrays.
    let eff_density =
        crate::actions::land_density::stacked_density(ctx.db, gd, &person, &sheet).max(0.1);
    let cond = check_realm_condition(&person, gd, eff_density);

    // R3_C02 P1-10 / RC16-5A-08 (`IC-W16-M1-01`): honor `confirm_bare == Some(true)` (or legacy
    // `extras["confirm_bare"]`) to run a bare attempt burning NO pill when `!cond.met`.
    let legacy_confirm = person.extras.get("confirm_bare").and_then(Value::as_bool) == Some(true);
    let bare_confirmed = confirm_bare == Some(true) || (confirm_bare.is_none() && legacy_confirm);
    let mut pill_rank = -1_i64;
    let mut pill_to_consume: Option<ItemId> = None;
    let p_str = pid.to_string();
    if let Some(pi) = pill_item_id {
        if !cond.met {
            if !bare_confirmed {
                let bare = breakthrough_chance(&person, gd, &sheet, -1, false, 0.0).total;
                return err(
                    "needs_confirm",
                    format!(
                        "Realm breakthrough condition is not met. Confirm bare attempt ({:.3}%) to proceed without burning a pill.",
                        100.0 * bare
                    ),
                );
            }
            if legacy_confirm && let Some(p) = ctx.db.people.get_mut(pid) {
                p.extras.shift_remove("confirm_bare");
            }
        } else {
            let Some(iid) = parse_item_id(pi) else {
                return err("pill_not_owned", format!("pill '{pi}' is not owned"));
            };
            let Some(pill_it) = ctx
                .db
                .items
                .get(iid)
                .filter(|it| is_item_available(it, &p_str))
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
                .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
                .unwrap_or(0)
                .max(0);
            pill_to_consume = Some(iid);
        }
    } else if let Some((iid, q)) = auto_pick_breakthrough_pill(pid, &person, gd, ctx) {
        // RC15-5A-38 / RC16-5A-08 (`game_session.gd:8507-8517`): holding the right pill while the
        // realm condition is unmet must ask for confirmation unless `confirm_bare` acknowledges it.
        if !cond.met {
            if !bare_confirmed {
                let bare = breakthrough_chance(&person, gd, &sheet, -1, false, 0.0).total;
                return err(
                    "needs_confirm",
                    format!(
                        "Condition not met. This would be a bare attempt at {:.3}%, burning no pill.",
                        100.0 * bare
                    ),
                );
            }
            if legacy_confirm && let Some(p) = ctx.db.people.get_mut(pid) {
                p.extras.shift_remove("confirm_bare");
            }
        } else {
            pill_rank = q;
            pill_to_consume = Some(iid);
        }
    }

    if pill_rank < 0 && !bare_attempt_left(&person, gd) {
        return err(
            "bare_cap_reached",
            "Bare breakthrough attempt limit reached for this realm step.",
        );
    }

    let tal_key = format!("breakthrough_talisman_used:{}", person.realm_index);
    let tal_used = person.talisman_used.unwrap_or(false)
        || person.extras.get(&tal_key).and_then(Value::as_bool) == Some(true);
    let armed_flag = person
        .extras
        .get("utility_talisman:breakthrough")
        .and_then(Value::as_bool)
        == Some(true);
    let talisman_to_consume =
        resolve_breakthrough_talisman(pid, &person, pill_rank, use_talisman, tal_used, ctx);
    let apply_talisman = talisman_to_consume.is_some();

    let advancing_realm = sim_rules::cultivation::ladder::at_great_perfection(&person, gd);
    let trib_step =
        (advancing_realm && ctx.session.tribulation_enabled && is_tribulation_enabled(gd))
            .then(|| step_for_realm(gd, person.realm_index))
            .flatten();
    if let Some(ref step) = trib_step
        && sim_combat::tribulation_rules::bosses_for_step(gd, &step.id).is_empty()
    {
        return err(
            "tribulation_compile_failed",
            format!("No bosses available for '{}'.", step.id),
        );
    }

    let pav = person
        .location_id
        .as_deref()
        .map_or(PavilionQuote::inactive(), |loc| {
            tinh_that_pavilion_quote(gd, ctx.db, &person, loc)
        });
    let player_holder = ctx.holder_of(pid);
    let pavilion_active =
        pav.active && (pav.fee_lt <= 0.0 || ctx.db.ledger.balance(&player_holder) >= pav.fee_lt);
    let eff_tinh_that_pp = if pavilion_active {
        pav.tinh_that_pp
    } else {
        0.0
    };
    let eff_pavilion_backlash = if pavilion_active {
        pav.backlash_mult
    } else {
        1.0
    };
    let protector = breakthrough_protector(ctx.db, &person);

    // IC-12 (`RC5A-P0-02`): apply `breakthrough_talisman_bonus(gd)` ONCE via `apply_talisman`.
    let mut chance = breakthrough_chance(
        &person,
        gd,
        &sheet,
        pill_rank,
        apply_talisman,
        eff_tinh_that_pp,
    )
    .total
    .clamp(0.0, 1.0);

    // RC5A-P1-15: Capability #22 (Hồi Quang Phản Chiếu) & #23 (Thiêu Thọ Phá Cảnh).
    let caps = person_capabilities(&person);
    let mut step_used = cap_used_has(&person, "22") || cap_used_has(&person, "23");
    let gate = gate_factor(gd, person.realm_index);
    let tau = if apply_talisman {
        breakthrough_talisman_bonus(gd) * gate
    } else {
        0.0
    };
    let held_pills = pill_to_consume
        .and_then(|iid| ctx.db.items.get(iid))
        .and_then(|it| it.qty)
        .map_or(0_i64, |q| q.floor().max(0.0) as i64);
    let max_life = lifespan_max(&person, gd, &sheet).total;
    let cap22_years = capability_param_f64(gd, 22, "years_left", 5.0);
    let mut cap22_triggered = false;
    if pill_rank >= 0 && caps.contains(&22) && !step_used && (max_life - person.age) < cap22_years {
        let base_q = (chance - tau).max(0.0);
        let s_guard = guard_success(&person, gd, held_pills, base_q);
        chance = (q_desperate(gd, base_q, tau, s_guard) + tau).clamp(0.0, 1.0);
        cap22_triggered = true;
        step_used = true;
    }

    // Snapshot before consuming items/stones so tribulation errors roll back cleanly.
    let prev_person = person.clone();
    let prev_pill = pill_to_consume.and_then(|id| ctx.db.items.get(id).cloned().map(|it| (id, it)));
    let prev_tal =
        talisman_to_consume.and_then(|id| ctx.db.items.get(id).cloned().map(|it| (id, it)));

    // RC5A-P1-25: pay holding sect treasury (or burn if unheld) and track for rollback refund.
    let pavilion_paid: Option<(f64, Option<SectId>)> = if pavilion_active && pav.fee_lt > 0.0 {
        pay_pavilion_fee(ctx.db, &player_holder, pav.fee_lt, pav.holding_sect)
    } else {
        None
    };

    if let Some(iid) = pill_to_consume {
        consume_one_item(ctx, iid);
    }
    if let Some(tid) = talisman_to_consume {
        let kept = sim_rules::crafting::talismans::roll_keep(Some(&sheet), gd, ctx.rng);
        if !kept {
            consume_one_item(ctx, tid);
        }
        if let Some(p) = ctx.db.people.get_mut(pid) {
            p.talisman_used = Some(true);
            p.extras.insert(tal_key, Value::Bool(true));
            clear_armed_breakthrough_talisman(p);
        }
    } else if armed_flag && let Some(p) = ctx.db.people.get_mut(pid) {
        clear_armed_breakthrough_talisman(p);
    }

    let mut working = ctx.db.people.get(pid).cloned().unwrap_or(person);
    if cap22_triggered {
        mark_cap_used(&mut working, "22");
    }
    let mut out = resolve_attempt(
        &mut working,
        gd,
        &sheet,
        ctx.rng,
        chance,
        &AttemptOptions {
            is_pill: pill_rank >= 0,
            defer_advance: trib_step.is_some(),
            pill_rank,
            tinh_that_pp: eff_tinh_that_pp,
            pavilion_backlash_mult: eff_pavilion_backlash,
            protector,
            ..AttemptOptions::default()
        },
    );

    // RC14-5A-18: Cap #23 (Thiêu Thọ Phá Cảnh) requires explicit opt-in (`burn_life_retry == true`)
    // and clears the one-shot flag after consumption so lifespan is never burned silently.
    let legacy_burn_flag = working
        .extras
        .shift_remove("burn_life_retry")
        .and_then(|v| v.as_bool())
        == Some(true);
    let burn_retry_opt_in = burn_life || legacy_burn_flag;
    if !out.success
        && !out.died
        && working.alive
        && pill_rank >= 0
        && caps.contains(&23)
        && !step_used
        && burn_retry_opt_in
    {
        let burn = burn_cost(&working, gd);
        let sh_retry = crate::views::fight::fight_compile::build_full_sheet(
            &working,
            ctx.db,
            gd,
            crate::views::fight::fight_compile::CompileGraphs {
                dao_graph: ctx.dao_graph,
                mastery_idx: ctx.mastery_idx,
                way_catalog: ctx.way_catalog,
                ..crate::views::fight::fight_compile::CompileGraphs::default()
            },
        );
        let life_left = lifespan_max(&working, gd, &sh_retry).total - working.age;
        if burn > 0.0 && life_left > burn {
            let mut preview = working.clone();
            preview.age += burn;
            let sh_preview = crate::views::fight::fight_compile::build_full_sheet(
                &preview,
                ctx.db,
                gd,
                crate::views::fight::fight_compile::CompileGraphs {
                    dao_graph: ctx.dao_graph,
                    mastery_idx: ctx.mastery_idx,
                    way_catalog: ctx.way_catalog,
                    ..crate::views::fight::fight_compile::CompileGraphs::default()
                },
            );
            let q = breakthrough_chance(
                &preview,
                gd,
                &sh_preview,
                pill_rank,
                false,
                eff_tinh_that_pp,
            )
            .total
            .clamp(0.0, 1.0);
            let ins = failure_insight(gd, preview.failed_pills);
            let s_guard = guard_success(&preview, gd, (held_pills - 1).max(0), q);
            let retry_chance = q_retry(gd, q, ins, s_guard, gate).clamp(0.0, 1.0);
            if retry_chance > 1e-9 {
                working.age += burn;
                mark_cap_used(&mut working, "23");
                out = resolve_attempt(
                    &mut working,
                    gd,
                    &sh_preview,
                    ctx.rng,
                    retry_chance,
                    &AttemptOptions {
                        is_pill: true,
                        defer_advance: trib_step.is_some(),
                        pill_rank,
                        tinh_that_pp: eff_tinh_that_pp,
                        pavilion_backlash_mult: eff_pavilion_backlash,
                        protector,
                        ..AttemptOptions::default()
                    },
                );
            }
        }
    }

    if let Some(p) = ctx.db.people.get_mut(pid) {
        *p = working.clone();
    }

    if out.success {
        if let Some(step) = trib_step {
            // RC15-5A-15: the pavilion sanctuary mitigates ONLY the Ascension tribulation
            // (oracle `game_session.gd:8899-8990`); ordinary realm tribulations run unmitigated.
            match run_tribulation_step(pid, &working, &step, gd, true, Some(false), ctx) {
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
                Err((code, msg)) => {
                    if let Some(p) = ctx.db.people.get_mut(pid) {
                        *p = prev_person;
                    }
                    if let Some((id, it)) = prev_pill {
                        ctx.db.upsert_item(id, it);
                    }
                    if let Some((id, it)) = prev_tal {
                        ctx.db.upsert_item(id, it);
                    }
                    if let Some((paid, sect_opt)) = pavilion_paid {
                        refund_pavilion_fee(ctx.db, &player_holder, paid, sect_opt);
                    }
                    return err(code, msg);
                }
            }
        }
        let prev_realm = prev_person.realm_index;
        let mut awakened: Vec<String> = Vec::new();
        let pts_delta = if out.deferred {
            let mut pts = 0;
            if let Some(p) = ctx.db.people.get_mut(pid) {
                pts = enter_next_realm(p, gd);
            }
            pts
        } else {
            out.points
        };
        let sandbox_tainted = ctx.session.cheated
            || ctx.session.playthrough_mode == "sandbox"
            || crate::lifecycle::is_sandbox_latched(ctx.db);
        let mut did_realm_advance = false;
        if let Some(p) = ctx.db.people.get_mut(pid)
            && p.realm_index > prev_realm
        {
            did_realm_advance = true;
            // RC15-5A-47: record the age of every realm breakthrough (`game_session.gd:~9561`).
            let mut ages = p
                .breakthrough_ages
                .as_ref()
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            ages.insert(p.realm_index.to_string(), json!(p.age));
            p.breakthrough_ages = Some(Value::Object(ages));
            // RC16-5A-08 (`game_session.gd:9572-9574`): unlock heirloom insect colonies within realm+1.
            let new_realm = p.realm_index;
            if let Some(cols) = p.insect_colonies.as_mut().and_then(Value::as_array_mut) {
                for c in cols.iter_mut().filter_map(Value::as_object_mut) {
                    if c.get("heirloom_locked").and_then(Value::as_bool) == Some(true) {
                        let col_tier = c
                            .get("tier")
                            .or_else(|| c.get("realm_index"))
                            .and_then(Value::as_i64)
                            .unwrap_or(0)
                            .clamp(0, 4);
                        if col_tier <= new_realm + 1 {
                            c.insert("heirloom_locked".to_owned(), Value::Bool(false));
                        }
                    }
                }
            }
            // RC15-5A-12 (`IC-W15-M1-C02B`): Capability #24 (Mutation Awakening) rolls the
            // linh-can awakening pass on every realm breakthrough (`game_session.gd:~9583`).
            if caps.contains(&24) {
                let mut lc = sim_rules::character::linh_can::LinhCan::from_person(p);
                awakened = lc.awakening_pass(gd, ctx.rng);
                if !awakened.is_empty() {
                    lc.write_to_person(p);
                }
            }
            // RC16-5A-08 (`game_session.gd:9566-9569`): preserve non-zero `hoa_than_root_tier`,
            // clamp `1..=5`, and gate `hoa_than_root_tiers` knowledge on non-sandbox legitimacy.
            if p.realm_index >= 4 && prev_realm < 4 {
                let tier_val = if p.hoa_than_root_tier.unwrap_or(0) > 0 {
                    p.hoa_than_root_tier.unwrap_or(1).clamp(1, 5)
                } else {
                    let bc = (sim_rules::character::linh_can::LinhCan::from_person(p).base_count()
                        as i64)
                        .clamp(1, 5);
                    p.hoa_than_root_tier = Some(bc);
                    bc
                };
                let can_record_tiers = !sandbox_tainted
                    && ctx.session.playthrough_mode != "observer"
                    && ctx.session.playthrough_status != "observer"
                    && p.birth_mode.as_deref() == Some("thien_dinh");
                if can_record_tiers {
                    let mut tiers = ctx
                        .session
                        .knowledge
                        .get("hoa_than_root_tiers")
                        .and_then(Value::as_array)
                        .cloned()
                        .unwrap_or_default();
                    let tv = json!(tier_val);
                    if !tiers.contains(&tv) {
                        tiers.push(tv);
                    }
                    ctx.session.knowledge.insert(
                        "hoa_than_root_tiers".to_owned(),
                        Value::Array(tiers.clone()),
                    );
                    p.extras
                        .insert("hoa_than_root_tiers".to_owned(), Value::Array(tiers));
                }
            }
            p.bare_attempts = 0;
            p.talisman_used = Some(false);
            p.extras.shift_remove(&format!(
                "breakthrough_talisman_used:{}",
                p.realm_index.saturating_sub(1)
            ));
        }
        if !awakened.is_empty() {
            crate::codex_discovery::record_codex_player_variants(ctx.session, ctx.db);
        }
        if did_realm_advance {
            ctx.db.mark_hook_dirty_with_pinned(pid);
        }
        let awaken_note = if awakened.is_empty() {
            String::new()
        } else {
            format!(" Mutation awakened: {}.", awakened.join(", "))
        };
        ack(
            "attempt_breakthrough",
            if pts_delta > 0 && did_realm_advance {
                format!(
                    "succeeded: breakthrough complete (+{pts_delta} Đạo Đồ points, +1 free respec token).{awaken_note}"
                )
            } else if pts_delta > 0 {
                format!(
                    "succeeded: breakthrough complete (+{pts_delta} Đạo Đồ points).{awaken_note}"
                )
            } else if did_realm_advance {
                format!("succeeded: breakthrough complete (+1 free respec token).{awaken_note}")
            } else {
                format!("succeeded: breakthrough complete.{awaken_note}")
            },
        )
    } else if out.died {
        end_player_life(
            ctx,
            pid,
            DEATH_CAUSE_QI_DEVIATION.to_owned(),
            None,
            "player_qi_deviation",
            false,
        );
        ack(
            "attempt_breakthrough",
            "failed with fatal qi deviation.".to_owned(),
        )
    } else {
        if out.backlash
            && let Some(p) = ctx.db.people.get_mut(pid)
        {
            crate::actions::combat_settle_life::append_person_scar(
                p,
                "qi_deviation",
                "Qi Deviation Meridian Scar",
                ctx.year,
                None,
                "grave",
            );
        }
        ack(
            "attempt_breakthrough",
            if out.backlash {
                "failed: breakthrough unsuccessful with qi backlash.".to_owned()
            } else {
                "failed: breakthrough unsuccessful.".to_owned()
            },
        )
    }
}
