//! Stepped `sealing_job` / `multi_job` Phù Bảo workshop handlers (`RC14-5A-03`, `RC14-5A-12`, `RC14-5A-39`).

use std::collections::BTreeMap;

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, ItemRecord};
use sim_rules::crafting::talismans::{
    TalismanOddsInput, ink_cost_full, is_sealable_art, resolve_art_sealed_element, talisman_odds_gd,
};
use sim_state::{MoneyCause, WorldDb};

use crate::actions::{ActionCtx, ack, err, item_template_id, parse_item_id};

use super::refining_quotes::{
    add_skill_xp, build_sheet_for, home_work_eff_level, person_has_trait_hook,
};
use super::refining_sealing_mats::{
    SealCfg, accepted_sealing_elements, can_alloc_items, collect_known_art_ids,
    has_phu_bao_pattern, is_non_empty_obj, phu_bao_sealed_l4_pts, phu_bao_unit_value,
    resolve_sealing_materials, seat_talisman_hall_success, validate_sealing_source_item,
};
use super::refining_shared::origin_market_of_materials;
use super::{RefiningArgs, VALID_MULTI_KINDS, wire_tier_to_idx};

/// Atomically cancels any active `sealing_job` / `multi_job`, releasing/re-merging reserved items
/// and refunding escrowed `reserved_ink` through `MoneyLedger`.
pub(crate) fn cancel_sealing_job_inner(
    db: &mut WorldDb,
    pid: PersonId,
) -> Result<(i64, Vec<String>), &'static str> {
    let Some(p) = db.people.get(pid) else {
        return Err("no_player");
    };
    let sj_obj = p.sealing_job.as_ref().and_then(Value::as_object).cloned();
    let mj_obj = p
        .extras
        .get("multi_job")
        .and_then(Value::as_object)
        .cloned();
    if !sj_obj.as_ref().is_some_and(|m| !m.is_empty())
        && !mj_obj.as_ref().is_some_and(|m| !m.is_empty())
    {
        return Err("no_sealing_job");
    }
    let (mut restored_ids, mut restored_ink): (Vec<String>, i64) = (Vec::new(), 0);
    for obj in [sj_obj.as_ref(), mj_obj.as_ref()].into_iter().flatten() {
        restored_ink = restored_ink.max(
            obj.get("reserved_ink")
                .and_then(Value::as_i64)
                .unwrap_or(0)
                .max(0),
        );
        let mut push = |s: &str| {
            if !s.is_empty() && !restored_ids.iter().any(|x| x == s) {
                restored_ids.push(s.to_owned());
            }
        };
        if let Some(tid) = obj
            .get("source_item_id")
            .or_else(|| obj.get("target_item_id"))
            .and_then(Value::as_str)
        {
            push(tid);
        }
        if let Some(arr) = obj.get("reserved_items").and_then(Value::as_array) {
            for v in arr.iter().filter_map(Value::as_str) {
                push(v);
            }
        }
    }
    let p_str = pid.to_string();
    for raw in &restored_ids {
        let Some(iid) = parse_item_id(raw) else {
            continue;
        };
        let split_info = db.items.get(iid).and_then(|it| {
            (it.owner_id.as_deref() == Some(p_str.as_str())).then(|| {
                (
                    it.extras
                        .get("split_from")
                        .and_then(Value::as_str)
                        .and_then(parse_item_id),
                    it.qty.unwrap_or(1.0),
                )
            })
        });
        if let Some((Some(orig_id), qty)) = split_info
            && let Some(orig) = db.items.get_mut(orig_id)
            && orig.owner_id.as_deref() == Some(p_str.as_str())
            // RC15-5A-39: never merge into a stack that left the free inventory meanwhile.
            && orig.consigned != Some(true)
            && orig.reserved != Some(true)
            && orig.lost != Some(true)
            && orig.extras.get("destroyed_year").is_none_or(Value::is_null)
        {
            orig.qty = Some(orig.qty.unwrap_or(0.0) + qty);
            let _ = db.remove_item(iid);
            continue;
        }
        if let Some(it) = db.items.get_mut(iid)
            && it.owner_id.as_deref() == Some(p_str.as_str())
        {
            it.reserved = Some(false);
            it.extras.shift_remove("reserved_reason");
            it.extras.shift_remove("split_from");
        }
    }
    if restored_ink > 0 {
        let holder = if db.ledger.player_id() == Some(pid) {
            sim_state::Holder::Player
        } else {
            sim_state::Holder::Npc(pid)
        };
        let _ = db.ledger.mint(
            &holder,
            restored_ink as f64,
            &MoneyCause::Custom("sealing_refund".to_owned()),
        );
    }
    if let Some(pm) = db.people.get_mut(pid) {
        pm.sealing_job = None;
        pm.extras.shift_remove("multi_job");
    }
    Ok((restored_ink, restored_ids))
}

pub(super) fn op_cancel_sealing_job(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    match cancel_sealing_job_inner(ctx.db, pid) {
        Ok((ink, ids)) => ack(
            "cancel_sealing_job",
            format!(
                "cancelled active sealing job (restored {ink} LT, {} item(s))",
                ids.len()
            ),
        ),
        Err(code) => err(code, "no active sealing job"),
    }
}

pub(super) fn op_multi_begin(
    pid: PersonId,
    args: &RefiningArgs<'_>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let kind = args.recipe_id.map(str::trim).unwrap_or("");
    if kind == "closed_door" || kind == "retreat_until_ripe" {
        return err(
            "use_turn_verb",
            "Use run_turn_verb (closed_door / retreat_until_ripe) so world time advances accurately.",
        );
    }
    if !VALID_MULTI_KINDS.contains(&kind) {
        return err(
            "invalid_multi_kind",
            format!("Unsupported multi-season job kind '{kind}'."),
        );
    }
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let scfg = SealCfg::from_gd(gd, 2);
    let (min_realm, max_r, skill_key) = (scfg.min_realm, scfg.max_r, scfg.skill_key);
    let Some(p) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    if is_non_empty_obj(p.sealing_job.as_ref()) || is_non_empty_obj(p.extras.get("multi_job")) {
        return err(
            "sealing_job_active",
            "Cancel or finish the active sealing job before starting another.",
        );
    }
    if p.sealing_exhaustion_seasons > 0 {
        return err(
            "sealing_exhausted",
            format!(
                "Sealing Exhaustion active ({} season(s) remaining).",
                p.sealing_exhaustion_seasons
            ),
        );
    }
    if p.realm_index < min_realm {
        return err(
            "realm_too_low",
            format!("Phù Bảo sealing requires realm {min_realm}+."),
        );
    }
    let p_str = pid.to_string();
    let src_iid = if let Some(raw) = args.item_id.map(str::trim).filter(|s| !s.is_empty()) {
        let Some(iid) = parse_item_id(raw) else {
            return err("not_owned", format!("sealing item '{raw}' is not owned"));
        };
        let Some(it) = ctx.db.items.get(iid) else {
            return err("not_owned", format!("sealing item '{raw}' is not owned"));
        };
        if let Err(r) = validate_sealing_source_item(gd, &p, it, &p_str) {
            return *r;
        }
        Some(iid)
    } else {
        None
    };
    let (src_tpl, item_tier, src_art) = src_iid.and_then(|iid| ctx.db.items.get(iid)).map_or_else(
        || (String::new(), min_realm, String::new()),
        |it| {
            let tpl = item_template_id(it);
            let tpl_s = if tpl.is_empty() {
                it.base.clone().unwrap_or_default()
            } else {
                tpl.to_owned()
            };
            let art = it
                .arts
                .as_ref()
                .and_then(Value::as_array)
                .and_then(|a| a.first())
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            (tpl_s, it.tier.unwrap_or(min_realm), art)
        },
    );
    // RC14-5A-12: 1-based wire tier (`3..=5 -> 2..=4`).
    let eff_tier = if let Some(req_t) = args.tier {
        let idx = match wire_tier_to_idx(u8::try_from(req_t).unwrap_or(0)) {
            Ok(t) => t,
            Err(r) => return *r,
        };
        if idx < min_realm || idx > max_r {
            return err(
                "invalid_tier",
                format!(
                    "Phù Bảo tier {req_t} must be in {}..={}.",
                    min_realm + 1,
                    max_r + 1
                ),
            );
        }
        idx
    } else {
        item_tier.max(min_realm).min(max_r)
    };
    if eff_tier > p.realm_index {
        return err(
            "realm_too_low",
            format!(
                "Tier {} Phù Bảo requires realm {eff_tier} (have {}).",
                eff_tier + 1,
                p.realm_index
            ),
        );
    }
    if !has_phu_bao_pattern(&p, eff_tier) {
        return err(
            "pattern_required",
            format!(
                "Tier {} Phù Bảo requires learning its pattern first.",
                eff_tier + 1
            ),
        );
    }
    let tier_min_lv = gd
        .crafting_talismans
        .config
        .get("min_level_by_tier")
        .and_then(DataVal::as_list)
        .and_then(|l| {
            l.get((eff_tier as usize).min(l.len().saturating_sub(1)))?
                .as_i64()
        })
        .unwrap_or(0);
    let req_skill = scfg.pb_min_skill.max(tier_min_lv);
    let skill_lv = p
        .skills
        .as_ref()
        .and_then(|m| m.get(skill_key))
        .map_or(0, |s| s.level);
    if skill_lv < req_skill {
        return err(
            "skill_too_low",
            format!("Phù Bảo sealing requires {skill_key} level {req_skill} (have {skill_lv})."),
        );
    }
    // RC14-5A-03: resolve `sealed_art_id` strictly from player's known arts + `is_sealable_art`.
    let known_arts = collect_known_art_ids(&p);
    let explicit_art = args
        .extra_key
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| (!src_art.is_empty()).then_some(src_art.as_str()));
    let sealed_art_id = if let Some(aid) = explicit_art {
        if !known_arts.iter().any(|k| k == aid) {
            return err(
                "art_not_known",
                format!("Sealed art '{aid}' is not a known combat art."),
            );
        }
        let Some(art_def) = gd.combat_arts.get_by_key(aid) else {
            return err("art_not_known", format!("Unknown combat art '{aid}'."));
        };
        if let Err((code, reason)) = is_sealable_art(art_def) {
            return err(code, reason);
        }
        aid.to_owned()
    } else {
        if known_arts.is_empty() {
            return err("art_not_known", "No known combat art available to seal.");
        }
        let (mut first_err, mut picked) = (None, None);
        for aid in &known_arts {
            if let Some(art_def) = gd.combat_arts.get_by_key(aid) {
                match is_sealable_art(art_def) {
                    Ok(()) => {
                        picked = Some(aid.clone());
                        break;
                    }
                    Err(e) if first_err.is_none() => first_err = Some(e),
                    Err(_) => {}
                }
            }
        }
        match picked {
            Some(aid) => aid,
            None => {
                let (code, reason) = first_err.unwrap_or((
                    "art_not_sealable",
                    "No known combat art is eligible for Phù Bảo sealing.".to_owned(),
                ));
                return err(code, reason);
            }
        }
    };
    let Some(art_def) = gd.combat_arts.get_by_key(&sealed_art_id) else {
        return err("art_not_known", "Sealed art definition missing.");
    };
    let sealed_element = resolve_art_sealed_element(art_def);
    let mat_takes = match resolve_sealing_materials(
        ctx,
        gd,
        pid,
        &p,
        args.material_ids,
        eff_tier,
        &sealed_element,
    ) {
        Ok(m) => m,
        Err(r) => return *r,
    };
    let unit_val = phu_bao_unit_value(Some(gd), eff_tier);
    let ink_fee = ink_cost_full(gd, unit_val, 0.0, 0, true, scfg.charges, 0.0).max(1);
    let holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < ink_fee as f64 {
        return err(
            "insufficient_stones",
            format!("Need {ink_fee} LT ink escrow to begin sealing."),
        );
    }
    // RC16-5A-14 (`talismans.gd:2207-2350`): Phù Bảo sealing consumes ONLY structural materials
    // and escrowed ink — optional source artifact/talisman (`src_iid`) is locked separately and
    // NEVER inserted into `reserved_items` (consumed list).
    let mut reserve_plan: BTreeMap<u32, usize> = BTreeMap::new();
    for (raw_id, cnt) in mat_takes {
        *reserve_plan.entry(raw_id).or_insert(0) += cnt;
    }
    let splits_needed: u32 = reserve_plan
        .iter()
        .filter(|&(raw_id, take)| {
            ItemId::from_u32(*raw_id)
                .and_then(|id| ctx.db.items.get(id))
                .is_some_and(|it| (*take as f64) + 1e-6 < it.qty.unwrap_or(1.0))
        })
        .count() as u32;
    if !can_alloc_items(ctx.db, splits_needed) {
        return err("alloc_failed", "item ID allocation failed");
    }
    if let Err(e) = ctx.db.ledger.burn(
        &holder,
        ink_fee as f64,
        &MoneyCause::Custom("sealing_escrow".to_owned()),
    ) {
        return err("insufficient_stones", e.to_string());
    }
    let mut reserved_item_ids: Vec<String> = Vec::with_capacity(reserve_plan.len());
    for (raw_id, take) in reserve_plan {
        let Some(iid) = ItemId::from_u32(raw_id) else {
            continue;
        };
        let have = ctx.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0);
        if (take as f64) + 1e-6 < have {
            if let Some(split_id) = ItemId::from_u32(ctx.db.alloc_id("items"))
                && let Some(mut split_rec) = ctx.db.items.get(iid).cloned()
            {
                if let Some(orig) = ctx.db.items.get_mut(iid) {
                    orig.qty = Some(have - take as f64);
                }
                split_rec.id = split_id.to_string();
                split_rec.qty = Some(take as f64);
                split_rec.reserved = Some(true);
                split_rec.extras.insert(
                    "reserved_reason".to_owned(),
                    Value::String("talisman_sealing".to_owned()),
                );
                split_rec
                    .extras
                    .insert("split_from".to_owned(), Value::String(iid.to_string()));
                ctx.db.upsert_item(split_id, split_rec);
                reserved_item_ids.push(split_id.to_string());
            }
        } else if let Some(it) = ctx.db.items.get_mut(iid) {
            it.reserved = Some(true);
            it.extras.insert(
                "reserved_reason".to_owned(),
                Value::String("talisman_sealing".to_owned()),
            );
            reserved_item_ids.push(iid.to_string());
        }
    }
    if let Some(siid) = src_iid
        && let Some(it) = ctx.db.items.get_mut(siid)
    {
        it.reserved = Some(true);
        it.extras.insert(
            "reserved_reason".to_owned(),
            Value::String("talisman_sealing_source".to_owned()),
        );
    }
    let season_idx = (eff_tier - min_realm).max(0) as usize;
    let max_steps = gd
        .crafting_talismans
        .config
        .get("phu_bao")
        .and_then(|c| c.get("seasons")?.as_list())
        .and_then(|l| l.get(season_idx.min(l.len().saturating_sub(1)))?.as_i64())
        .and_then(|v| u64::try_from(v).ok())
        .unwrap_or(2)
        .max(1);
    if let Some(pm) = ctx.db.people.get_mut(pid) {
        let src_s = src_iid.map(|i| i.to_string());
        let job = json!({
            "kind": kind, "template_id": src_tpl, "sealed_art_id": sealed_art_id,
            "sealed_element": sealed_element, "tier": eff_tier, "step": 0, "max_steps": max_steps,
            "paused": false, "reserved_ink": ink_fee,
            "source_item_id": src_s,
            "target_item_id": src_s,
            "reserved_items": reserved_item_ids,
        });
        pm.sealing_job = Some(job.clone());
        pm.extras.insert("multi_job".to_owned(), job);
    }
    ack(
        "multi_begin",
        format!(
            "started multi-season job '{kind}' (T{}, escrowed {ink_fee} LT)",
            eff_tier + 1
        ),
    )
}

pub(super) fn op_multi_step(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let next_season = match crate::actions::refining::check_refining_season_budget(ctx, pid, 1.0) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let (kind, step, max_steps, mut job) = {
        let Some(p) = ctx.db.people.get(pid) else {
            return err("no_player", "character missing");
        };
        let Some(job) = p
            .sealing_job
            .as_ref()
            .or_else(|| p.extras.get("multi_job"))
            .and_then(Value::as_object)
            .filter(|m| !m.is_empty())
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
            .unwrap_or("seal_phu_bao")
            .to_owned();
        if kind == "closed_door" || kind == "retreat_until_ripe" {
            return err(
                "use_turn_verb",
                "Use run_turn_verb (closed_door / retreat_until_ripe) so world time advances accurately.",
            );
        }
        let step = job.get("step").and_then(Value::as_u64).unwrap_or(0) + 1;
        let max_steps = job.get("max_steps").and_then(Value::as_u64).unwrap_or(2);
        (kind, step, max_steps, job)
    };
    let done = step >= max_steps;
    if !(kind == "seal_phu_bao" && done) {
        if let Some(p) = ctx.db.people.get_mut(pid) {
            if done {
                p.sealing_job = None;
                p.extras.shift_remove("multi_job");
            } else {
                job.insert("step".to_owned(), json!(step));
                let jv = Value::Object(job);
                p.sealing_job = Some(jv.clone());
                p.extras.insert("multi_job".to_owned(), jv);
            }
        }
        crate::actions::commit_season_budget(ctx, pid, next_season);
        let verb = if done { "completed" } else { "stepped" };
        return ack(
            "multi_step",
            format!("{verb} multi-season job '{kind}' ({step}/{max_steps})"),
        );
    }
    // RC14-5A-39: validate ALL preconditions & item ID availability BEFORE mutating job/budget!
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    if !can_alloc_items(ctx.db, 1) {
        return err("alloc_failed", "item ID allocation failed");
    }
    let base_scfg = SealCfg::from_gd(gd, 2);
    let eff_tier = job
        .get("tier")
        .and_then(Value::as_i64)
        .unwrap_or(base_scfg.min_realm)
        .clamp(base_scfg.min_realm, base_scfg.max_r);
    let scfg = SealCfg::from_gd(gd, eff_tier);
    let sealed_art_id = job
        .get("sealed_art_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let Some(art_def) = gd.combat_arts.get_by_key(&sealed_art_id) else {
        return err("art_not_known", "Sealed combat art is invalid or missing.");
    };
    let sealed_element = job
        .get("sealed_element")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map_or_else(|| resolve_art_sealed_element(art_def), str::to_owned);
    let Some(p_snap) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let sk_lv = p_snap
        .skills
        .as_ref()
        .and_then(|m| m.get(scfg.skill_key))
        .map_or(0, |s| s.level);
    let sh = build_sheet_for(ctx, gd, &p_snap);
    // RC15-5A-42: canonical root purity (elements, variants, and tempered road).
    let lc = sim_rules::character::linh_can::LinhCan::from_person(&p_snap);
    let thuy_p = lc.purity("thuy");
    let elem_p = accepted_sealing_elements(gd, &sealed_element)
        .iter()
        .map(|e| lc.purity(e))
        .fold(0.0_f64, f64::max);
    // RC15-5A-14: the talisman altar is a home work, not the `thanh_mac_phu` formation.
    let altar_lv = home_work_eff_level(ctx.db, pid, "talisman_altar");
    let Some(odds_bd) = talisman_odds_gd(
        gd,
        &TalismanOddsInput {
            template_id: &sealed_art_id,
            tier: eff_tier,
            is_phu_bao: true,
            skill_lv: sk_lv,
            than_hon: sh.effective("than_hon", &p_snap),
            thuy_purity: thuy_p,
            elem_match_purity: elem_p,
            altar_level_eff: altar_lv,
            talisman_success_total: sh.total("talisman_success"),
            seat_hall_success: seat_talisman_hall_success(ctx, gd, &p_snap),
        },
    ) else {
        return err("art_not_known", "Could not evaluate Phù Bảo sealing odds.");
    };
    let odds = odds_bd.total.clamp(5.0, 95.0);
    let tal_power = sh.total("talisman_power_pct");
    let is_callig = person_has_trait_hook(Some(gd), &p_snap, "calligrapher", "craft:talismans");

    let succeeded = f64::from(ctx.rng.randf()) * 100.0 < odds;
    let sealed_id_opt = if succeeded {
        let Some(new_id) = ItemId::from_u32(ctx.db.alloc_id("items")) else {
            return err("alloc_failed", "item ID allocation failed");
        };
        Some(new_id)
    } else {
        None
    };

    let reserved_ink = job
        .get("reserved_ink")
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0);
    let reserved_ids: Vec<String> = job
        .get("reserved_items")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let source_item_id = job
        .get("source_item_id")
        .or_else(|| job.get("target_item_id"))
        .and_then(Value::as_str)
        .map(str::to_owned);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.sealing_job = None;
        p.extras.shift_remove("multi_job");
    }
    crate::actions::commit_season_budget(ctx, pid, next_season);
    let sealed_mats: Vec<(ItemId, f64, f64)> = reserved_ids
        .iter()
        .filter(|rid| source_item_id.as_deref() != Some(rid.as_str()))
        .filter_map(|rid| {
            let iid = parse_item_id(rid)?;
            let it = ctx.db.items.get(iid)?;
            Some((iid, 0.0, it.value.unwrap_or(1.0) * it.qty.unwrap_or(1.0)))
        })
        .collect();
    let origin_market = origin_market_of_materials(ctx.db, &sealed_mats);
    for rid in &reserved_ids {
        // RC16-5A-14: never destroy optional source reference item even on legacy saved jobs.
        if source_item_id.as_deref() == Some(rid.as_str()) {
            continue;
        }
        if let Some(iid) = parse_item_id(rid) {
            let _ = ctx.db.remove_item(iid);
        }
    }
    if let Some(ref sraw) = source_item_id
        && let Some(siid) = parse_item_id(sraw)
        && let Some(it) = ctx.db.items.get_mut(siid)
    {
        it.reserved = Some(false);
        it.extras.shift_remove("reserved_reason");
    }
    let xp_gain = scfg.xp_base * scfg.xp_mult * if succeeded { 1.0 } else { scfg.fail_frac };
    if let Some(pm) = ctx.db.people.get_mut(pid) {
        pm.sealing_exhaustion_seasons = if succeeded {
            scfg.exhaust_ok
        } else {
            scfg.exhaust_fail
        };
        add_skill_xp(pm, scfg.skill_key, xp_gain, scfg.xp_per_lv, scfg.max_lv);
    }
    let Some(sealed_id) = sealed_id_opt else {
        let mut refunded = 0_i64;
        if is_callig && reserved_ink > 1 {
            refunded = ((reserved_ink as f64) * scfg.fail_refund_frac)
                .floor()
                .max(0.0) as i64;
            refunded = refunded.min(reserved_ink - 1);
            if refunded > 0 {
                let holder = ctx.holder_of(pid);
                let _ = ctx.db.ledger.mint(
                    &holder,
                    refunded as f64,
                    &MoneyCause::Custom("calligrapher_fail_refund".to_owned()),
                );
            }
        }
        return ack(
            "multi_step",
            format!(
                "seal_phu_bao failed (odds {odds:.1}%, refund={refunded} LT, exhaustion={} seasons)",
                scfg.exhaust_fail
            ),
        );
    };
    let l4_pts = phu_bao_sealed_l4_pts(Some(gd), sk_lv, tal_power);
    let full_v = (phu_bao_unit_value(Some(gd), eff_tier) as f64) * scfg.charges;
    let mut extras = sim_core::OrdMap::new();
    extras.insert(
        "sealed_art_id".to_owned(),
        Value::String(sealed_art_id.clone()),
    );
    extras.insert(
        "sealed_element".to_owned(),
        Value::String(sealed_element.clone()),
    );
    extras.insert("sealed_l4_pts".to_owned(), json!(l4_pts));
    extras.insert("blind_auto_arm".to_owned(), Value::Bool(true));
    ctx.db.upsert_item(
        sealed_id,
        ItemRecord {
            id: sealed_id.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("talisman".to_owned()),
            template_id: Some("phu_bao".to_owned()),
            name: Some(format!("Phù Bảo: {sealed_art_id}")),
            is_phu_bao: Some(true),
            bound: Some(false),
            reserved: Some(false),
            tier: Some(eff_tier),
            rarity: Some(eff_tier + 2),
            quality: Some(json!(0)),
            qty: Some(1.0),
            charges: Some(scfg.charges),
            max_charges: Some(scfg.charges),
            default_guard: Some(Value::String("hp_le_50".to_owned())),
            v_q0: Some(full_v),
            value: Some(full_v),
            maker_id: Some(pid.to_string()),
            origin_market,
            blind_auto_arm: Some(true),
            sealed_art_id: Some(sealed_art_id),
            sealed_element: (!sealed_element.is_empty()).then_some(sealed_element),
            sealed_l4_pts: Some(json!(l4_pts)),
            extras,
            ..ItemRecord::default()
        },
    );
    let _ = sim_story::quests::stages::on_item_crafted(ctx.db, pid, sealed_id, ctx.abs_season());
    ack(
        "multi_step",
        format!(
            "completed seal_phu_bao ({step}/{max_steps}), sealed {sealed_id} (T{}, exhaustion={})",
            eff_tier + 1,
            scfg.exhaust_ok
        ),
    )
}

pub(super) fn op_multi_continue(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let raw = [p.sealing_job.as_ref(), p.extras.get("multi_job")]
        .into_iter()
        .flatten()
        .find(|v| v.as_object().is_some_and(|m| !m.is_empty()));
    let Some(mut job) = raw.and_then(Value::as_object).cloned() else {
        return err("no_paused_job", "no paused multi-season job to continue");
    };
    if job.get("paused").and_then(Value::as_bool) != Some(true) {
        return err("job_not_paused", "multi-season job is not paused");
    }
    job.insert("paused".to_owned(), Value::Bool(false));
    let jv = Value::Object(job);
    p.sealing_job = Some(jv.clone());
    p.extras.insert("multi_job".to_owned(), jv);
    ack("multi_continue", "resumed multi-season job".to_owned())
}

pub(super) fn op_multi_end(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    match cancel_sealing_job_inner(ctx.db, pid) {
        Ok((ink, ids)) => ack(
            "multi_end",
            format!(
                "ended multi-season job (restored {ink} LT, {} item(s))",
                ids.len()
            ),
        ),
        Err("no_sealing_job") => ack("multi_end", "ended multi-season job".to_owned()),
        Err(code) => err(code, "cannot end multi-season job"),
    }
}
