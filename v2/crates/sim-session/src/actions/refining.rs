//! Refining, forging, multi-step kiln, and talisman / Phu Bao workshop operations.
//!
//! Enforces strict Great Project `dan_lo` kiln pre-checks (`quote_gp_kiln_strict`), real material
//! validation & consumption, named-blueprint/uniqueness/realm/skill gates (`check_named`), real
//! `sim_rules::crafting::refinery` odds & affixes, natal attunement on `nurture`, and ownership
//! guards across all talisman operations.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{IdKey, ItemId, PersonId};
use sim_data::{DataVal, ItemRecord};
use sim_rules::crafting::refinery::{
    KilnQuote, OP_CUSTOM, OP_NAMED, RefineRequest, artifact_affix_count_for_grade,
    grade_power_mults_from_gd, quote_gp_kiln_strict, roll_affixes_gd,
    success_chance as refinery_success_chance, tier_value_scales_from_gd,
};
use sim_state::{Holder, MoneyCause};

use crate::actions::{ActionCtx, ack, err, parse_item_id};
use crate::views::resolve_person_id;

#[path = "refining_talisman.rs"]
mod refining_talisman;
use refining_talisman::{
    op_artifact_upgrade, op_attune_natal, op_cancel_sealing_job, op_learn_scroll, op_multi_begin,
    op_multi_continue, op_multi_end, op_multi_step, op_reattune_masterwork_art,
    op_set_phu_bao_flag, op_set_talisman_guard, op_toggle_utility_talisman,
};

const VALID_ARTIFACT_BASES: &[&str] = &[
    "phi_kiem",
    "an",
    "chuong",
    "ho_lo",
    "thuan",
    "giap",
    "phien",
    "cham",
    "ky",
    "phu",
    "tien_tieu",
    "cam",
    "mao",
    "co",
    "kinh",
    "huong_lo",
    "dang",
    "lac_thiet",
    "loi_truong",
    "nhan",
    "ngoc_boi",
    "dao_bao",
    "cung",
    "thuong",
    "con",
    "ban_tinh",
    "but_long",
    "quat_so",
    "chuong_rong",
    "bua_ren",
    "keo_cat",
    "sao_do",
];
pub(super) const VALID_UTILITY_CONTEXTS: &[&str] = &[
    "travel",
    "explore",
    "cultivate",
    "stealth",
    "shield",
    "sense",
    "breakthrough",
    "craft",
    "market",
];
pub(super) const VALID_MULTI_KINDS: &[&str] =
    &["closed_door", "retreat_until_ripe", "seal_phu_bao"];

/// Input parameters for [`handle_refining_op`].
pub struct RefiningArgs<'a> {
    pub op: &'a str,
    pub item_id: Option<&'a str>,
    pub recipe_id: Option<&'a str>,
    pub tier: Option<u32>,
    pub material_ids: &'a [String],
    pub extra_key: Option<&'a str>,
}

/// Dispatches all 14 `Command::RefiningOp` verbs.
pub fn handle_refining_op(args: &RefiningArgs<'_>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let tier = args.tier.unwrap_or(1);
    match args.op.trim() {
        "custom_forge" => op_custom_forge(pid, args.recipe_id, tier, args.material_ids, ctx),
        "named_forge" => op_named_forge(pid, args.recipe_id, tier, args.material_ids, ctx),
        "tier_raise" => op_artifact_upgrade(
            pid,
            args.item_id,
            "tier_raise",
            false,
            args.material_ids,
            ctx,
        ),
        "commission_tier_raise" => op_artifact_upgrade(
            pid,
            args.item_id,
            "commission_tier_raise",
            true,
            args.material_ids,
            ctx,
        ),
        "temper_affixes" => op_artifact_upgrade(
            pid,
            args.item_id,
            "temper_affixes",
            false,
            args.material_ids,
            ctx,
        ),
        "elevate_grade" => op_artifact_upgrade(
            pid,
            args.item_id,
            "elevate_grade",
            false,
            args.material_ids,
            ctx,
        ),
        "reattune_masterwork_art" => {
            op_reattune_masterwork_art(pid, args.item_id, args.extra_key, ctx)
        }
        "attune_natal" | "nurture" => op_attune_natal(pid, args.item_id, args.op.trim(), ctx),
        "learn_blueprint" => op_learn_scroll(pid, args.item_id, false, ctx),
        "multi_begin" => op_multi_begin(pid, args.recipe_id, ctx),
        "multi_step" => op_multi_step(pid, ctx),
        "multi_continue" => op_multi_continue(pid, ctx),
        "multi_end" => op_multi_end(pid, ctx),
        other => err(
            "unknown_refining_op",
            format!("Unknown refining op '{other}'."),
        ),
    }
}

/// Dispatches all 6 `Command::TalismanOp` verbs.
pub fn handle_talisman_op(
    op: &str,
    pattern_id: Option<&str>,
    item_id: Option<&str>,
    slot_index: Option<u32>,
    flag: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    match op.trim() {
        "learn_talisman_pattern" => op_learn_scroll(pid, item_id, true, ctx),
        "cancel_sealing_job" => op_cancel_sealing_job(pid, ctx),
        "set_talisman_guard" => op_set_talisman_guard(pid, item_id, pattern_id, slot_index, ctx),
        "toggle_utility_talisman" => {
            op_toggle_utility_talisman(pid, pattern_id, item_id, flag, ctx)
        }
        "set_phu_bao_safety_latch" => op_set_phu_bao_flag(pid, "phu_bao_safety_latch", flag, ctx),
        "set_phu_bao_blind_auto_arm" => {
            op_set_phu_bao_flag(pid, "phu_bao_blind_auto_arm", flag, ctx)
        }
        other => err(
            "unknown_talisman_op",
            format!("Unknown talisman op '{other}'."),
        ),
    }
}

pub(super) fn active_kiln_quote(pid: PersonId, fuel_base: i64, ctx: &ActionCtx<'_>) -> KilnQuote {
    let holder: Holder = ctx.holder_of(pid);
    let purse_lt = ctx.db.ledger.balance(&holder).floor().max(0.0) as i64;
    let loc_id = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("");
    let gp = (!loc_id.is_empty())
        .then(|| {
            ctx.db
                .great_projects
                .get(&loc_id.to_owned())
                .filter(|rec| rec.kind == "dan_lo" && rec.stage > rec.damaged_stage)
        })
        .flatten();
    if let Some(rec) = gp {
        let gp_fee = rec
            .extras
            .get("use_fee")
            .and_then(Value::as_i64)
            .unwrap_or(50)
            .max(0);
        let fuel_mult = rec
            .extras
            .get("fuel_mult")
            .and_then(Value::as_f64)
            .unwrap_or(0.85)
            .clamp(0.7, 1.0);
        let fuel_with_gp = ((fuel_base as f64) * fuel_mult).ceil().max(1.0) as i64;
        quote_gp_kiln_strict(purse_lt, true, gp_fee, fuel_with_gp, fuel_base)
    } else {
        quote_gp_kiln_strict(purse_lt, false, 0, fuel_base, fuel_base)
    }
}

pub(super) fn debit_kiln_quote(
    pid: PersonId,
    quote: KilnQuote,
    cause_tag: &str,
    ctx: &mut ActionCtx<'_>,
) -> Option<Reply> {
    if !quote.ok {
        return Some(err(
            "insufficient_stones",
            format!(
                "Need {} LT (fuel {} + kiln fee {}).",
                quote.total_lt, quote.fuel, quote.gp_fee
            ),
        ));
    }
    let holder = ctx.holder_of(pid);
    if quote.fuel > 0 {
        let _ = ctx.db.ledger.burn(
            &holder,
            quote.fuel as f64,
            &MoneyCause::Custom(cause_tag.to_owned()),
        );
    }
    if quote.use_gp_kiln && quote.gp_fee > 0 {
        let _ = ctx.db.ledger.burn(
            &holder,
            quote.gp_fee as f64,
            &MoneyCause::Custom("gp_kiln_fee".to_owned()),
        );
    }
    None
}

pub(super) fn validate_materials(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    material_ids: &[String],
    min_count: usize,
) -> Result<Vec<(ItemId, f64, f64)>, Box<Reply>> {
    if material_ids.len() < min_count {
        return Err(Box::new(err(
            "missing_materials",
            format!("Requires at least {min_count} owned material(s)."),
        )));
    }
    let p_str = pid.to_string();
    let equipped_vals = ctx.db.people.get(pid).and_then(|p| p.equipped.as_ref());
    let mut out = Vec::with_capacity(material_ids.len());
    let mut seen = Vec::with_capacity(material_ids.len());
    for mid in material_ids {
        let Some(iid) = parse_item_id(mid) else {
            return Err(Box::new(err(
                "invalid_material",
                format!("Unknown material '{mid}'."),
            )));
        };
        if seen.contains(&iid) {
            return Err(Box::new(err(
                "duplicate_material",
                format!("Duplicate material '{mid}'."),
            )));
        }
        seen.push(iid);
        let Some(it) = ctx.db.items.get(iid) else {
            return Err(Box::new(err(
                "invalid_material",
                format!("Material '{mid}' not found."),
            )));
        };
        if it.owner_id.as_deref() != Some(p_str.as_str()) {
            return Err(Box::new(err(
                "not_owned",
                format!("Material '{mid}' is not owned."),
            )));
        }
        if it.bound == Some(true) || it.consigned == Some(true) || it.reserved == Some(true) {
            return Err(Box::new(err(
                "material_locked",
                format!("Material '{mid}' cannot be consumed."),
            )));
        }
        let id_s = iid.to_string();
        let is_eq = equipped_vals
            .and_then(Value::as_object)
            .is_some_and(|m| m.values().any(|v| v.as_str() == Some(id_s.as_str())));
        if is_eq {
            return Err(Box::new(err(
                "material_equipped",
                format!("Unequip '{mid}' first."),
            )));
        }
        let kind = it.kind.as_deref().unwrap_or("");
        if !matches!(
            kind,
            "material" | "ore" | "beast_material" | "special" | "herb" | "beast_core"
        ) {
            return Err(Box::new(err(
                "invalid_material",
                format!("Item '{mid}' (kind '{kind}') is not a forging material."),
            )));
        }
        out.push((iid, it.rarity.unwrap_or(1) as f64, it.value.unwrap_or(10.0)));
    }
    Ok(out)
}

pub(super) fn consume_material_units(ctx: &mut ActionCtx<'_>, mats: &[(ItemId, f64, f64)]) {
    for &(iid, _, _) in mats {
        let rem = ctx.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0) - 1.0;
        if rem <= 1e-6 {
            let _ = ctx.db.remove_item(iid);
        } else if let Some(it) = ctx.db.items.get_mut(iid) {
            it.qty = Some(rem);
        }
    }
}

pub(super) fn refiner_stats(ctx: &ActionCtx<'_>, pid: PersonId) -> (i64, i64, f64, f64, f64) {
    let Some(p) = ctx.db.people.get(pid) else {
        return (0, 0, 0.0, 0.0, 50.0);
    };
    let skill_lv = p
        .skills
        .as_ref()
        .and_then(|m| m.get("khi_dao"))
        .map_or(0, |s| s.level);
    let els = p
        .linh_can
        .as_ref()
        .and_then(|lc| lc.get("elements").and_then(Value::as_object));
    let hoa = els
        .and_then(|e| e.get("hoa").and_then(Value::as_f64))
        .unwrap_or(0.0);
    let kim = els
        .and_then(|e| e.get("kim").and_then(Value::as_f64))
        .unwrap_or(0.0);
    let ngo = p.thien_phu.as_ref().map_or(50.0, |tp| tp.ngo_tinh);
    (p.realm_index.max(0), skill_lv.max(0), hoa, kim, ngo)
}

fn required_khi_dao_level(
    gd: Option<&sim_data::GameData>,
    tier_idx: usize,
    op: &str,
    grade: usize,
) -> i64 {
    if let Some(d) = gd
        && let Some(lv) = d
            .crafting_refining
            .config
            .get("min_skill_by_tier")
            .and_then(DataVal::as_list)
            .and_then(|l| l.get(tier_idx))
            .and_then(DataVal::as_i64)
    {
        return lv
            + if op == OP_NAMED {
                (grade as i64).saturating_sub(1)
            } else {
                0
            };
    }
    (tier_idx as i64 * 2) + if op == OP_NAMED { grade as i64 } else { 0 }
}

fn op_custom_forge(
    pid: PersonId,
    base_opt: Option<&str>,
    tier: u32,
    material_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let base_id = base_opt.map(str::trim).unwrap_or("");
    let valid_base = VALID_ARTIFACT_BASES.contains(&base_id)
        || ctx.game_data.is_some_and(|gd| {
            gd.items_artifacts
                .bases
                .iter()
                .any(|b| b.get("id").and_then(DataVal::as_str) == Some(base_id))
        });
    if !valid_base {
        return err(
            "unknown_base",
            format!("unknown pháp bảo design '{base_id}'"),
        );
    }
    let clamped_tier = tier.clamp(1, 5);
    let tier_idx = (clamped_tier - 1) as usize;
    let (realm_idx, skill_lv, hoa, kim, ngo) = refiner_stats(ctx, pid);
    if (tier_idx as i64) > realm_idx {
        return err(
            "realm_too_low",
            format!("Tier {clamped_tier} requires realm {}.", tier_idx),
        );
    }
    let req_lv = required_khi_dao_level(ctx.game_data, tier_idx, OP_CUSTOM, 0);
    if skill_lv < (req_lv - 1).max(0) {
        return err(
            "skill_too_low",
            format!("Needs Khí Đạo level {req_lv} (you have {skill_lv})."),
        );
    }
    let mats = match validate_materials(ctx, pid, material_ids, 1) {
        Ok(m) => m,
        Err(r) => return *r,
    };
    let avg_rarity = mats.iter().map(|m| m.1).sum::<f64>() / (mats.len() as f64);
    let mat_val_sum: f64 = mats.iter().map(|m| m.2).sum();
    let fuel_base = 40_i64 * i64::from(clamped_tier);
    let quote = active_kiln_quote(pid, fuel_base, ctx);
    if let Some(reply) = debit_kiln_quote(pid, quote, "burn_custom_forge", ctx) {
        return reply;
    }
    consume_material_units(ctx, &mats);
    let odds = compute_refine_odds(
        ctx,
        &RefineOddsArgs {
            op: OP_CUSTOM,
            base_id,
            tier_idx,
            grade: 0,
            avg_rarity,
            skill_lv,
            hoa,
            kim,
            ngo,
            quote: &quote,
        },
    );
    if f64::from(ctx.rng.randf()) * 100.0 > odds {
        return ack(
            "custom_forge",
            format!(
                "forging {base_id} T{clamped_tier} failed (odds {odds:.1}%, paid {} LT)",
                quote.total_lt
            ),
        );
    }
    let Some(iid) = ItemId::from_raw(ctx.db.alloc_id("items")) else {
        return err("alloc_failed", "item ID allocation failed");
    };
    let mut extras = sim_core::OrdMap::new();
    let rolled_mods = roll_affixes_json(ctx, tier_idx, 0);
    if !rolled_mods.is_empty() {
        extras.insert("modifiers".to_owned(), Value::Array(rolled_mods));
    }
    extras.insert("maker_id".to_owned(), Value::String(pid.to_string()));
    let value = (mat_val_sum + quote.fuel as f64 * 0.5)
        .max(30.0 * f64::from(clamped_tier))
        .round();
    ctx.db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            template_id: Some(base_id.to_owned()),
            name: Some(format!("Forged {base_id} T{clamped_tier}")),
            kind: Some("artifact".to_owned()),
            owner_id: Some(pid.to_string()),
            tier: Some(i64::from(clamped_tier)),
            grade: Some(0),
            qty: Some(1.0),
            value: Some(value),
            extras,
            ..ItemRecord::default()
        },
    );
    ack(
        "custom_forge",
        format!(
            "forged {iid} ({base_id} T{clamped_tier}, paid {} LT, odds {odds:.1}%)",
            quote.total_lt
        ),
    )
}

fn op_named_forge(
    pid: PersonId,
    named_opt: Option<&str>,
    tier: u32,
    material_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let tpl = named_opt.map(str::trim).unwrap_or("");
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let Some(ndef) = (!tpl.is_empty() && !tpl.starts_with("__"))
        .then(|| gd.named_items.get_by_key(tpl))
        .flatten()
    else {
        return err(
            "unknown_named_template",
            format!("unknown named template '{tpl}'"),
        );
    };
    if ndef.unique {
        return err(
            "not_craftable",
            "unique or non-craftable artifact cannot be forged",
        );
    }
    let has_bp = ctx
        .db
        .people
        .get(pid)
        .is_some_and(|p| p.known_blueprints.iter().any(|v| v.as_str() == Some(tpl)));
    if !has_bp {
        return err(
            "unknown_blueprint",
            format!("blueprint '{tpl}' is not known"),
        );
    }
    let grade = ndef.grade.max(1) as usize;
    let max_tier = gd
        .crafting_refining
        .config
        .get("difficulty")
        .and_then(DataVal::as_list)
        .map_or(5, |l| l.len().max(1));
    let clamped_tier = tier.clamp(1, max_tier.min(5) as u32);
    let tier_idx = (clamped_tier - 1) as usize;
    let min_bp_tier = gd
        .crafting_refining
        .config
        .get("blueprint_min_tier")
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(grade.min(l.len().saturating_sub(1))))
        .and_then(DataVal::as_i64)
        .unwrap_or(0) as usize;
    if tier_idx < min_bp_tier {
        return err(
            "tier_below_blueprint_min",
            format!("blueprint requires at least Tier {}", min_bp_tier + 1),
        );
    }
    let (realm_idx, skill_lv, hoa, kim, ngo) = refiner_stats(ctx, pid);
    if (tier_idx as i64) > realm_idx {
        return err(
            "realm_too_low",
            format!("Tier {clamped_tier} needs realm {tier_idx}."),
        );
    }
    let req_lv = required_khi_dao_level(Some(gd), tier_idx, OP_NAMED, grade);
    if skill_lv < (req_lv - 1).max(0) {
        return err(
            "skill_too_low",
            format!("Needs Khí Đạo level {req_lv} (you have {skill_lv})."),
        );
    }
    let mats = match validate_materials(ctx, pid, material_ids, 1) {
        Ok(m) => m,
        Err(r) => return *r,
    };
    let avg_rarity = mats.iter().map(|m| m.1).sum::<f64>() / (mats.len() as f64);
    let base_id = if ndef.base.is_empty() {
        "phi_kiem"
    } else {
        ndef.base.as_str()
    };
    let fuel_base = 60_i64 * i64::from(clamped_tier) * (grade.min(4) as i64);
    let quote = active_kiln_quote(pid, fuel_base, ctx);
    if let Some(reply) = debit_kiln_quote(pid, quote, "burn_named_forge", ctx) {
        return reply;
    }
    consume_material_units(ctx, &mats);
    let odds = compute_refine_odds(
        ctx,
        &RefineOddsArgs {
            op: OP_NAMED,
            base_id,
            tier_idx,
            grade,
            avg_rarity,
            skill_lv,
            hoa,
            kim,
            ngo,
            quote: &quote,
        },
    );
    if f64::from(ctx.rng.randf()) * 100.0 > odds {
        return ack(
            "named_forge",
            format!(
                "forging named {tpl} failed (odds {odds:.1}%, paid {} LT)",
                quote.total_lt
            ),
        );
    }
    let Some(iid) = ItemId::from_raw(ctx.db.alloc_id("items")) else {
        return err("alloc_failed", "item ID allocation failed");
    };
    let mut extras = sim_core::OrdMap::new();
    let mods: Vec<Value> = ndef
        .modifiers
        .iter()
        .map(|md| json!({"key": md.key, "value": md.value, "scope": md.scope}))
        .collect();
    if !mods.is_empty() {
        extras.insert("modifiers".to_owned(), Value::Array(mods));
    }
    if !ndef.lore.is_empty() {
        extras.insert("lore".to_owned(), Value::String(ndef.lore.clone()));
    }
    extras.insert("maker_id".to_owned(), Value::String(pid.to_string()));
    let value = (120.0 * f64::from(clamped_tier) * (1.0 + (mats.len() as f64) * 0.1)).round();
    ctx.db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            template_id: Some(tpl.to_owned()),
            named: Some(tpl.to_owned()),
            name: Some(ndef.name.clone()),
            kind: Some("artifact".to_owned()),
            owner_id: Some(pid.to_string()),
            bound: Some(true),
            tier: Some(i64::from(clamped_tier)),
            grade: Some(i64::from(ndef.grade.max(1))),
            qty: Some(1.0),
            value: Some(value),
            extras,
            ..ItemRecord::default()
        },
    );
    ack(
        "named_forge",
        format!(
            "forged bound named artifact {iid} ({tpl}, consumed {} mat)",
            mats.len()
        ),
    )
}

pub(super) struct RefineOddsArgs<'a> {
    pub(super) op: &'a str,
    pub(super) base_id: &'a str,
    tier_idx: usize,
    grade: usize,
    pub(super) avg_rarity: f64,
    pub(super) skill_lv: i64,
    pub(super) hoa: f64,
    pub(super) kim: f64,
    pub(super) ngo: f64,
    pub(super) quote: &'a KilnQuote,
}

pub(super) fn compute_refine_odds(ctx: &ActionCtx<'_>, args: &RefineOddsArgs<'_>) -> f64 {
    let Some(gd) = ctx.game_data else {
        return (55.0 + args.skill_lv as f64 * 4.0 + (args.ngo - 45.0) * 0.6).clamp(20.0, 95.0);
    };
    let req = RefineRequest {
        op: args.op.to_owned(),
        base_id: args.base_id.to_owned(),
        tier: args.tier_idx.min(4),
        from_tier: args.tier_idx.saturating_sub(1).min(3),
        grade: args.grade.min(3),
        avg_rarity: args.avg_rarity,
        skill_level: args.skill_lv,
        hoa_purity: args.hoa,
        kim_purity: args.kim,
        ngo_tinh: args.ngo,
        purse_lt: args.quote.total_lt.max(0),
        gp_active: args.quote.use_gp_kiln,
        gp_fee: args.quote.gp_fee,
        tier_value_scales: tier_value_scales_from_gd(gd),
        grade_power_mults: grade_power_mults_from_gd(gd),
        ..RefineRequest::default()
    };
    refinery_success_chance(gd, &req).total.clamp(5.0, 98.0)
}

fn roll_affixes_json(ctx: &mut ActionCtx<'_>, tier_idx: usize, grade: usize) -> Vec<Value> {
    let Some(gd) = ctx.game_data else {
        return Vec::new();
    };
    let count = artifact_affix_count_for_grade(gd, grade).max(1);
    roll_affixes_gd(gd, tier_idx.min(4), &[], count, ctx.rng)
        .into_iter()
        .map(|a| json!({"id": a.id, "word": a.word, "stat": a.stat, "op": "add", "value": a.value, "scope": a.scope}))
        .collect()
}

pub(super) fn require_owned_item(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    item_opt: Option<&str>,
    must_be_artifact: bool,
) -> Result<(ItemId, String, i64, i64), Box<Reply>> {
    let raw = item_opt.map(str::trim).unwrap_or("");
    let label = if must_be_artifact { "artifact" } else { "item" };
    let Some(iid) = parse_item_id(raw) else {
        return Err(Box::new(err(
            "not_owned",
            format!("{label} '{raw}' is not owned"),
        )));
    };
    let p_str = pid.to_string();
    match ctx.db.items.get(iid) {
        Some(it)
            if it.owner_id.as_deref() == Some(p_str.as_str())
                && it.consigned != Some(true)
                && it.reserved != Some(true)
                && (!must_be_artifact || it.kind.as_deref() == Some("artifact")) =>
        {
            Ok((
                iid,
                raw.to_owned(),
                it.tier.unwrap_or(1),
                it.grade.unwrap_or(0),
            ))
        }
        _ => Err(Box::new(err(
            "not_owned",
            format!("{label} '{raw}' is not owned"),
        ))),
    }
}
