//! Artifact upgrades, natal attunement, talisman ops, and stepped multi-season jobs.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::PersonId;
use sim_data::DataVal;
use sim_rules::crafting::refinery::{OP_COMMISSION, OP_TEMPER_A, OP_TEMPER_B, OP_TIER_RAISE};

use crate::actions::{ActionCtx, ack, err, parse_item_id};

use super::{
    RefineOddsArgs, VALID_MULTI_KINDS, VALID_UTILITY_CONTEXTS, active_kiln_quote,
    compute_refine_odds, consume_material_units, debit_kiln_quote, refiner_stats,
    require_owned_item, validate_materials,
};

pub(super) fn op_artifact_upgrade(
    pid: PersonId,
    item_opt: Option<&str>,
    action: &str,
    commission: bool,
    material_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (iid, raw, cur_tier, cur_grade) = match require_owned_item(ctx, pid, item_opt, true) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let (realm_idx, skill_lv, hoa, kim, ngo) = refiner_stats(ctx, pid);
    let is_tier = matches!(action, "tier_raise" | "commission_tier_raise");
    let is_grade = action == "elevate_grade";
    if is_tier && cur_tier >= 5 {
        return err("max_tier", "Artifact is already at maximum tier 5.");
    }
    if is_tier && !commission && cur_tier > realm_idx {
        return err(
            "realm_too_low",
            format!("Raising past tier {cur_tier} requires realm {cur_tier}."),
        );
    }
    if is_grade && cur_grade >= 3 {
        return err("max_grade", "Artifact is already at maximum grade.");
    }
    let mats = match validate_materials(ctx, pid, material_ids, 1) {
        Ok(m) => m,
        Err(r) => return *r,
    };
    let avg_rarity = mats.iter().map(|m| m.1).sum::<f64>() / (mats.len() as f64);
    let base_cost = if commission {
        160 * cur_tier.max(1)
    } else {
        100 * cur_tier.max(1)
    };
    let quote = active_kiln_quote(pid, base_cost, ctx);
    if let Some(reply) = debit_kiln_quote(pid, quote, action, ctx) {
        return reply;
    }
    consume_material_units(ctx, &mats);
    let op_slug = if commission {
        OP_COMMISSION
    } else if is_tier {
        OP_TIER_RAISE
    } else if is_grade {
        OP_TEMPER_B
    } else {
        OP_TEMPER_A
    };
    let target_tier_idx = if is_tier {
        cur_tier as usize
    } else {
        cur_tier.saturating_sub(1) as usize
    };
    let odds = compute_refine_odds(
        ctx,
        &RefineOddsArgs {
            op: op_slug,
            base_id: "phi_kiem",
            tier_idx: target_tier_idx,
            grade: cur_grade.max(0) as usize,
            avg_rarity,
            skill_lv,
            hoa,
            kim,
            ngo,
            quote: &quote,
        },
    );
    if !commission && f64::from(ctx.rng.randf()) * 100.0 > odds {
        return ack(
            action,
            format!(
                "{action} on {raw} failed (odds {odds:.1}%, paid {} LT)",
                quote.total_lt
            ),
        );
    }
    if let Some(it) = ctx.db.items.get_mut(iid) {
        match action {
            "tier_raise" | "commission_tier_raise" => {
                it.tier = Some((cur_tier + 1).min(5));
                it.value = Some((it.value.unwrap_or(100.0) * 1.4).round());
            }
            "elevate_grade" => {
                it.grade = Some((cur_grade + 1).min(3));
                it.value = Some((it.value.unwrap_or(100.0) * 1.35).round());
            }
            _ => {
                let mut mods = it
                    .extras
                    .get("modifiers")
                    .and_then(Value::as_array)
                    .cloned()
                    .unwrap_or_default();
                let mut boosted = false;
                for m in &mut mods {
                    if let Some(obj) = m.as_object_mut()
                        && let Some(v) = obj.get("value").and_then(Value::as_f64)
                    {
                        obj.insert("value".to_owned(), json!((v * 1.12).round()));
                        boosted = true;
                    }
                }
                if !boosted {
                    mods.push(json!({"stat": "artifact_attack_pct", "op": "add", "value": 5.0 * cur_tier.max(1) as f64}));
                }
                it.extras.insert("modifiers".to_owned(), Value::Array(mods));
                it.value = Some((it.value.unwrap_or(100.0) * 1.15).round());
            }
        }
    }
    ack(
        action,
        format!(
            "{action} applied to {raw} (paid {} LT, odds {odds:.1}%)",
            quote.total_lt
        ),
    )
}

pub(super) fn op_reattune_masterwork_art(
    pid: PersonId,
    item_opt: Option<&str>,
    extra_key: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (iid, raw, _, _) = match require_owned_item(ctx, pid, item_opt, true) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let art_id = extra_key.map(str::trim).unwrap_or("");
    if art_id.is_empty() {
        return err("unknown_art", "reattune_masterwork_art requires an art ID");
    }
    if let Some(gd) = ctx.game_data
        && gd.combat_arts.get_by_key(art_id).is_none()
        && gd
            .items_artifacts
            .affixes
            .iter()
            .all(|a| a.get("id").and_then(DataVal::as_str) != Some(art_id))
    {
        return err("unknown_art", format!("unknown masterwork art '{art_id}'"));
    }
    if let Some(it) = ctx.db.items.get_mut(iid) {
        it.extras.insert(
            "masterwork_art".to_owned(),
            Value::String(art_id.to_owned()),
        );
    }
    ack(
        "reattune_masterwork_art",
        format!("reattuned {raw} to {art_id}"),
    )
}

pub(super) fn op_attune_natal(
    pid: PersonId,
    item_opt: Option<&str>,
    verb: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (iid, raw, _, _) = match require_owned_item(ctx, pid, item_opt, true) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let Some(p) = ctx.db.people.get(pid) else {
        return err("no_player", "character missing");
    };
    if p.natal_item_id.as_deref() == Some(raw.as_str()) {
        return err(
            "already_natal",
            "That artifact is already attuned as your natal treasure.",
        );
    }
    let spent = p.season_time_used.unwrap_or(0.0);
    if spent + 1e-9 >= 1.0 {
        return err(
            "season_spent",
            "Attuning a natal artifact takes a full season.",
        );
    }
    if let Some(it) = ctx.db.items.get_mut(iid) {
        it.bound = Some(true);
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.natal_item_id = Some(iid.to_string());
        p.season_time_used = Some((spent + 1.0).min(1.0));
    }
    ack(verb, format!("attuned natal artifact {raw}"))
}

pub(super) fn op_learn_scroll(
    pid: PersonId,
    item_opt: Option<&str>,
    is_talisman: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = item_opt.map(str::trim).unwrap_or("");
    let (label, action) = if is_talisman {
        ("talisman pattern", "learn_talisman_pattern")
    } else {
        ("artifact blueprint", "learn_blueprint")
    };
    let Some(iid) = parse_item_id(raw) else {
        return err("not_owned", format!("item '{raw}' is not an owned {label}"));
    };
    let p_str = pid.to_string();
    let id_val = match ctx.db.items.get(iid) {
        Some(it)
            if it.owner_id.as_deref() == Some(p_str.as_str())
                && if is_talisman {
                    matches!(it.kind.as_deref(), Some("pattern" | "talisman_pattern"))
                } else {
                    matches!(it.kind.as_deref(), Some("blueprint" | "artifact_blueprint"))
                } =>
        {
            it.template_id.clone().unwrap_or_else(|| it.id.clone())
        }
        _ => return err("not_owned", format!("item '{raw}' is not an owned {label}")),
    };
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let v = Value::String(id_val.clone());
        let list = if is_talisman {
            &mut p.known_talisman_patterns
        } else {
            &mut p.known_blueprints
        };
        if !list.contains(&v) {
            list.push(v);
        }
    }
    ack(action, format!("learned {label} {id_val}"))
}

pub(super) fn op_cancel_sealing_job(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    if !p
        .sealing_job
        .as_ref()
        .is_some_and(|v| v.as_object().is_some_and(|m| !m.is_empty()))
    {
        return err("no_sealing_job", "no active sealing job");
    }
    p.sealing_job = None;
    ack(
        "cancel_sealing_job",
        "cancelled active sealing job".to_owned(),
    )
}

pub(super) fn op_set_talisman_guard(
    pid: PersonId,
    item_opt: Option<&str>,
    guard_opt: Option<&str>,
    slot_index: Option<u32>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let gs = guard_opt.map(str::trim).unwrap_or("");
    if gs.is_empty() {
        return err("missing_guard_spec", "missing guard_spec or guard_text");
    }
    if let Some(raw) = item_opt.map(str::trim).filter(|s| !s.is_empty()) {
        let Some(iid) = parse_item_id(raw) else {
            return err("not_owned", format!("item '{raw}' is not owned"));
        };
        let p_str = pid.to_string();
        let Some(it) = ctx
            .db
            .items
            .get_mut(iid)
            .filter(|i| i.owner_id.as_deref() == Some(p_str.as_str()))
        else {
            return err("not_owned", format!("item '{raw}' is not owned"));
        };
        it.default_guard = Some(Value::String(gs.to_owned()));
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.insert(
            format!("talisman_guard:{}", slot_index.unwrap_or(0)),
            Value::String(gs.to_owned()),
        );
    }
    ack("set_talisman_guard", format!("set guard '{gs}'"))
}

pub(super) fn op_toggle_utility_talisman(
    pid: PersonId,
    context_opt: Option<&str>,
    item_opt: Option<&str>,
    flag: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let context = context_opt.map(str::trim).unwrap_or("");
    if !VALID_UTILITY_CONTEXTS.contains(&context) {
        return err(
            "unknown_utility_context",
            format!("Unknown utility talisman context '{context}'."),
        );
    }
    if let Some(raw) = item_opt.map(str::trim).filter(|s| !s.is_empty()) {
        let Some(iid) = parse_item_id(raw) else {
            return err("not_owned", format!("talisman '{raw}' is not owned"));
        };
        let p_str = pid.to_string();
        if ctx
            .db
            .items
            .get(iid)
            .is_none_or(|i| i.owner_id.as_deref() != Some(p_str.as_str()))
        {
            return err("not_owned", format!("talisman '{raw}' is not owned"));
        }
    }
    let enabled = flag.unwrap_or(true);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras
            .insert(format!("utility_talisman:{context}"), Value::Bool(enabled));
        if let Some(raw) = item_opt.map(str::trim).filter(|s| !s.is_empty()) {
            p.extras.insert(
                format!("utility_talisman_item:{context}"),
                Value::String(raw.to_owned()),
            );
        }
    }
    ack(
        "toggle_utility_talisman",
        format!("{context}: enabled={enabled}"),
    )
}

pub(super) fn op_set_phu_bao_flag(
    pid: PersonId,
    key: &str,
    flag: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let ok = ctx
        .db
        .items_by_owner(&pid.to_string())
        .iter()
        .filter_map(|i| ctx.db.items.get(*i))
        .any(|it| it.is_phu_bao == Some(true));
    if !ok {
        return err("no_phu_bao", "no Phù Bảo slotted");
    }
    let val = flag.unwrap_or(true);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.insert(key.to_owned(), Value::Bool(val));
    }
    ack(key, format!("{key}={val}"))
}

pub(super) fn op_multi_begin(
    pid: PersonId,
    kind_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let kind = kind_opt.map(str::trim).unwrap_or("");
    if !VALID_MULTI_KINDS.contains(&kind) {
        return err(
            "invalid_multi_kind",
            format!("Unsupported multi-season job kind '{kind}'."),
        );
    }
    let Some(p) = ctx.db.people.get(pid) else {
        return err("no_player", "character missing");
    };
    if kind == "seal_phu_bao" {
        if p.realm_index < 2 {
            return err(
                "realm_too_low",
                "Phù Bảo sealing requires Core Formation (realm 2+)",
            );
        }
        let p_str = pid.to_string();
        let has_talisman = ctx
            .db
            .items_by_owner(&p_str)
            .iter()
            .filter_map(|i| ctx.db.items.get(*i))
            .any(|it| it.kind.as_deref() == Some("talisman") && it.is_phu_bao != Some(true));
        if !has_talisman {
            return err(
                "missing_talisman",
                "Requires an owned talisman to seal into a Phù Bảo.",
            );
        }
    }
    if kind == "retreat_until_ripe" {
        let has_unripe = p
            .extras
            .get("herb_plots")
            .and_then(Value::as_array)
            .is_some_and(|arr| {
                arr.iter()
                    .any(|pl| pl.get("ripe").and_then(Value::as_bool) != Some(true))
            });
        if !has_unripe {
            return err("no_unripe_herb", "No planted unripe herb plot to wait for.");
        }
    }
    if let Some(pm) = ctx.db.people.get_mut(pid) {
        pm.extras.insert(
            "multi_job".to_owned(),
            json!({"kind": kind, "step": 0, "max_steps": 4, "paused": false}),
        );
    }
    ack("multi_begin", format!("started multi-season job '{kind}'"))
}

pub(super) fn op_multi_step(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let (kind, step, max_steps) = {
        let Some(p) = ctx.db.people.get_mut(pid) else {
            return err("no_player", "character missing");
        };
        let Some(mut job) = p
            .extras
            .get("multi_job")
            .and_then(Value::as_object)
            .cloned()
        else {
            return err("no_multi_run", "no active stepped multi-season run");
        };
        if job.get("paused").and_then(Value::as_bool) == Some(true) {
            return err("job_paused", "multi-season job is paused");
        }
        let kind = job
            .get("kind")
            .and_then(Value::as_str)
            .unwrap_or("closed_door")
            .to_owned();
        let step = job.get("step").and_then(Value::as_u64).unwrap_or(0) + 1;
        let max_steps = job.get("max_steps").and_then(Value::as_u64).unwrap_or(4);
        p.age += 0.25;
        p.season_time_used = Some(1.0);
        let mut done = step >= max_steps;
        if kind == "closed_door" || kind == "retreat_until_ripe" {
            p.tu_vi += 10.0 * (1.0 + p.realm_index.max(0) as f64 * 0.5);
        }
        if kind == "retreat_until_ripe"
            && let Some(Value::Array(plots)) = p.extras.get_mut("herb_plots")
        {
            let mut any_ripe = false;
            for slot in plots.iter_mut() {
                if let Some(o) = slot.as_object_mut() {
                    let next_age = o.get("age").and_then(Value::as_f64).unwrap_or(0.0) + 1.0;
                    let mat = o.get("mature_age").and_then(Value::as_f64).unwrap_or(4.0);
                    o.insert("age".to_owned(), json!(next_age));
                    o.insert("ripe".to_owned(), Value::Bool(next_age >= mat));
                    if next_age >= mat {
                        any_ripe = true;
                    }
                }
            }
            if any_ripe {
                done = true;
            }
        }
        if done {
            p.extras.shift_remove("multi_job");
        } else {
            job.insert("step".to_owned(), json!(step));
            p.extras.insert("multi_job".to_owned(), Value::Object(job));
        }
        (kind, step, if done { step } else { max_steps })
    };
    if kind == "seal_phu_bao" && step >= max_steps {
        let p_str = pid.to_string();
        let src_id = ctx.db.items_by_owner(&p_str).iter().copied().find(|&id| {
            ctx.db.items.get(id).is_some_and(|it| {
                it.kind.as_deref() == Some("talisman") && it.is_phu_bao != Some(true)
            })
        });
        if let Some(iid) = src_id {
            if let Some(it) = ctx.db.items.get_mut(iid) {
                it.is_phu_bao = Some(true);
                it.kind = Some("phu_bao".to_owned());
                it.bound = Some(true);
            }
            return ack(
                "multi_step",
                format!("completed seal_phu_bao ({step}/{max_steps}), sealed {iid}"),
            );
        }
    }
    if step >= max_steps {
        ack(
            "multi_step",
            format!("completed multi-season job '{kind}' ({step}/{max_steps})"),
        )
    } else {
        ack(
            "multi_step",
            format!("stepped multi-season job '{kind}' ({step}/{max_steps})"),
        )
    }
}

pub(super) fn op_multi_continue(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let Some(mut job) = p
        .extras
        .get("multi_job")
        .and_then(Value::as_object)
        .cloned()
    else {
        return err("no_paused_job", "no paused multi-season job to continue");
    };
    job.insert("paused".to_owned(), Value::Bool(false));
    p.extras.insert("multi_job".to_owned(), Value::Object(job));
    ack("multi_continue", "resumed multi-season job".to_owned())
}

pub(super) fn op_multi_end(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.shift_remove("multi_job");
    }
    ack("multi_end", "ended multi-season job".to_owned())
}
