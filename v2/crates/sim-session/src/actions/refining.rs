//! Refining, forging, multi-step kiln, and talisman / Phu Bao workshop operations (Wave 4 Lane 4B).
//!
//! Enforces Mutation Bug #2 (`64b8fa496`): whenever a Great Project `dan_lo` Master Kiln is active
//! at the player's current location with `gp_fee > 0`, combined `fuel + gp_fee` affordability is
//! pre-checked via [`quote_gp_kiln_strict`] before debiting stones or mutating any item.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{IdKey, ItemId};
use sim_data::ItemRecord;
use sim_rules::crafting::refinery::{KilnQuote, quote_gp_kiln_strict};
use sim_state::{Holder, MoneyCause};

use crate::actions::{ActionCtx, ack, err, parse_item_id};
use crate::views::resolve_person_id;

/// Known base法宝 designs matching `refinery.gd` / `v020_custom_forge_ref`.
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

/// Valid utility talisman contexts matching `talismans.gd` / `v033_toggle_utility_talisman_ref`.
const VALID_UTILITY_CONTEXTS: &[&str] = &[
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

/// Input parameters for [`handle_refining_op`].
pub struct RefiningArgs<'a> {
    /// Refining verb (`"custom_forge"`, `"named_forge"`, `"multi_begin"`, ...).
    pub op: &'a str,
    /// Optional target item ID.
    pub item_id: Option<&'a str>,
    /// Optional recipe or blueprint ID.
    pub recipe_id: Option<&'a str>,
    /// Optional target tier.
    pub tier: Option<u32>,
    /// Selected ingredient/material item IDs.
    pub material_ids: &'a [String],
    /// Optional auxiliary key (affix, art, or option token).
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
        "tier_raise" => op_artifact_upgrade(pid, args.item_id, "tier_raise", false, ctx),
        "commission_tier_raise" => {
            op_artifact_upgrade(pid, args.item_id, "commission_tier_raise", true, ctx)
        }
        "temper_affixes" => op_artifact_upgrade(pid, args.item_id, "temper_affixes", false, ctx),
        "elevate_grade" => op_artifact_upgrade(pid, args.item_id, "elevate_grade", false, ctx),
        "reattune_masterwork_art" => {
            op_reattune_masterwork_art(pid, args.item_id, args.extra_key, ctx)
        }
        "attune_natal" => op_attune_natal(pid, args.item_id, ctx),
        "nurture" => op_nurture(pid, args.item_id, ctx),
        "learn_blueprint" => op_learn_blueprint(pid, args.item_id, ctx),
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
        "learn_talisman_pattern" => op_learn_talisman_pattern(pid, item_id, ctx),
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

/// Computes strict Great Project `dan_lo` kiln quote at `pid`'s location (Mutation Bug #2).
fn active_kiln_quote(pid: sim_core::PersonId, fuel_base: i64, ctx: &ActionCtx<'_>) -> KilnQuote {
    let holder: Holder = ctx.holder_of(pid);
    let purse_lt = ctx.db.ledger.balance(&holder).floor().max(0.0) as i64;
    let loc_id = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("");
    let gp = if loc_id.is_empty() {
        None
    } else {
        ctx.db
            .great_projects
            .get(&loc_id.to_owned())
            .filter(|rec| rec.kind == "dan_lo" && rec.stage > rec.damaged_stage)
    };
    if let Some(rec) = gp {
        let gp_fee = rec
            .extras
            .get(&"use_fee".to_owned())
            .and_then(Value::as_i64)
            .unwrap_or(50)
            .max(0);
        let fuel_mult = rec
            .extras
            .get(&"fuel_mult".to_owned())
            .and_then(Value::as_f64)
            .unwrap_or(0.85)
            .clamp(0.7, 1.0);
        let fuel_with_gp = ((fuel_base as f64) * fuel_mult).ceil().max(1.0) as i64;
        quote_gp_kiln_strict(purse_lt, true, gp_fee, fuel_with_gp, fuel_base)
    } else {
        quote_gp_kiln_strict(purse_lt, false, 0, fuel_base, fuel_base)
    }
}

fn debit_kiln_quote(
    pid: sim_core::PersonId,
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

fn op_custom_forge(
    pid: sim_core::PersonId,
    base_opt: Option<&str>,
    tier: u32,
    material_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let base_id = base_opt.map(str::trim).unwrap_or("");
    if !VALID_ARTIFACT_BASES.contains(&base_id) {
        return err(
            "unknown_base",
            format!("unknown pháp bảo design '{base_id}'"),
        );
    }
    let clamped_tier = tier.clamp(1, 5);
    let fuel_base = 40_i64 * i64::from(clamped_tier);
    let quote = active_kiln_quote(pid, fuel_base, ctx);
    if let Some(reply) = debit_kiln_quote(pid, quote, "burn_custom_forge", ctx) {
        return reply;
    }
    let p_str = pid.to_string();
    for mid in material_ids {
        if let Some(miid) = parse_item_id(mid)
            && ctx
                .db
                .items
                .get(miid)
                .is_some_and(|it| it.owner_id.as_deref() == Some(p_str.as_str()))
        {
            let _ = ctx.db.remove_item(miid);
        }
    }
    let raw_iid = ctx.db.alloc_id("items");
    let Some(iid) = ItemId::from_raw(raw_iid) else {
        return err("alloc_failed", "item ID allocation failed");
    };
    let rec = ItemRecord {
        id: iid.to_string(),
        template_id: Some(base_id.to_owned()),
        name: Some(format!("Forged {base_id} T{clamped_tier}")),
        kind: Some("artifact".to_owned()),
        owner_id: Some(p_str),
        tier: Some(i64::from(clamped_tier)),
        grade: Some(0),
        qty: Some(1.0),
        value: Some(100.0 * f64::from(clamped_tier)),
        ..ItemRecord::default()
    };
    ctx.db.upsert_item(iid, rec);
    ack(
        "custom_forge",
        format!(
            "forged {iid} ({base_id} T{clamped_tier}, paid {} LT)",
            quote.total_lt
        ),
    )
}

fn op_named_forge(
    pid: sim_core::PersonId,
    named_opt: Option<&str>,
    tier: u32,
    _material_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let tpl = named_opt.map(str::trim).unwrap_or("");
    let valid = !tpl.is_empty()
        && !tpl.starts_with("__")
        && ctx.game_data.is_some_and(|gd| {
            gd.crafting_diagrams.diagrams.get_by_key(tpl).is_some()
                || gd.combat_items.get_by_key(tpl).is_some()
        });
    if !valid {
        return err(
            "unknown_named_template",
            format!("unknown named template '{tpl}'"),
        );
    }
    let clamped_tier = tier.clamp(1, 5);
    let quote = active_kiln_quote(pid, 60_i64 * i64::from(clamped_tier), ctx);
    if let Some(reply) = debit_kiln_quote(pid, quote, "burn_named_forge", ctx) {
        return reply;
    }
    let raw_iid = ctx.db.alloc_id("items");
    let Some(iid) = ItemId::from_raw(raw_iid) else {
        return err("alloc_failed", "item ID allocation failed");
    };
    let rec = ItemRecord {
        id: iid.to_string(),
        template_id: Some(tpl.to_owned()),
        named: Some(tpl.to_owned()),
        name: Some(tpl.to_owned()),
        kind: Some("artifact".to_owned()),
        owner_id: Some(pid.to_string()),
        tier: Some(i64::from(clamped_tier)),
        grade: Some(1),
        qty: Some(1.0),
        value: Some(250.0 * f64::from(clamped_tier)),
        ..ItemRecord::default()
    };
    ctx.db.upsert_item(iid, rec);
    ack(
        "named_forge",
        format!("forged named artifact {iid} ({tpl})"),
    )
}

fn op_artifact_upgrade(
    pid: sim_core::PersonId,
    item_opt: Option<&str>,
    action: &str,
    commission: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = item_opt.map(str::trim).unwrap_or("");
    let Some(iid) = parse_item_id(raw) else {
        return err(
            "not_owned",
            format!("item '{raw}' is not an owned artifact"),
        );
    };
    let p_str = pid.to_string();
    let (owned_art, cur_tier, cur_grade) = match ctx.db.items.get(iid) {
        Some(it)
            if it.owner_id.as_deref() == Some(p_str.as_str())
                && it.kind.as_deref() == Some("artifact") =>
        {
            (true, it.tier.unwrap_or(1), it.grade.unwrap_or(0))
        }
        _ => (false, 0, 0),
    };
    if !owned_art {
        return err(
            "not_owned",
            format!("item '{raw}' is not an owned artifact"),
        );
    }
    let base_cost = if commission {
        160 * cur_tier.max(1)
    } else {
        100 * cur_tier.max(1)
    };
    let quote = active_kiln_quote(pid, base_cost, ctx);
    if let Some(reply) = debit_kiln_quote(pid, quote, action, ctx) {
        return reply;
    }
    if let Some(it) = ctx.db.items.get_mut(iid) {
        match action {
            "tier_raise" | "commission_tier_raise" => {
                it.tier = Some((cur_tier + 1).min(5));
            }
            "elevate_grade" => {
                it.grade = Some((cur_grade + 1).min(3));
            }
            _ => {
                it.extras.insert("tempered".to_owned(), Value::Bool(true));
            }
        }
    }
    ack(
        action,
        format!("{action} applied to {raw} (paid {} LT)", quote.total_lt),
    )
}

fn op_reattune_masterwork_art(
    pid: sim_core::PersonId,
    item_opt: Option<&str>,
    extra_key: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = item_opt.map(str::trim).unwrap_or("");
    let Some(iid) = parse_item_id(raw) else {
        return err("not_owned", format!("artifact '{raw}' is not owned"));
    };
    let p_str = pid.to_string();
    let owned = ctx.db.items.get(iid).is_some_and(|it| {
        it.owner_id.as_deref() == Some(p_str.as_str()) && it.kind.as_deref() == Some("artifact")
    });
    if !owned {
        return err("not_owned", format!("artifact '{raw}' is not owned"));
    }
    let art_id = extra_key.map(str::trim).unwrap_or("default_art");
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

fn op_attune_natal(
    pid: sim_core::PersonId,
    item_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = item_opt.map(str::trim).unwrap_or("");
    let Some(iid) = parse_item_id(raw) else {
        return err("not_owned", format!("item '{raw}' is not owned"));
    };
    let p_str = pid.to_string();
    let owned = ctx
        .db
        .items
        .get(iid)
        .is_some_and(|it| it.owner_id.as_deref() == Some(p_str.as_str()));
    if !owned {
        return err("not_owned", format!("item '{raw}' is not owned"));
    }
    if let Some(it) = ctx.db.items.get_mut(iid) {
        it.bound = Some(true);
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.natal_item_id = Some(iid.to_string());
    }
    ack("attune_natal", format!("attuned natal artifact {raw}"))
}

fn op_nurture(pid: sim_core::PersonId, item_opt: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let raw = item_opt.map(str::trim).unwrap_or("");
    let Some(iid) = parse_item_id(raw) else {
        return err("not_owned", format!("item '{raw}' is not owned"));
    };
    let p_str = pid.to_string();
    let owned = ctx
        .db
        .items
        .get(iid)
        .is_some_and(|it| it.owner_id.as_deref() == Some(p_str.as_str()));
    if !owned {
        return err("not_owned", format!("item '{raw}' is not owned"));
    }
    if let Some(it) = ctx.db.items.get_mut(iid) {
        let cur = it
            .extras
            .get(&"nurture_xp".to_owned())
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        it.extras.insert("nurture_xp".to_owned(), json!(cur + 10.0));
    }
    ack("nurture", format!("nurtured {raw}"))
}

fn op_learn_blueprint(
    pid: sim_core::PersonId,
    item_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = item_opt.map(str::trim).unwrap_or("");
    let Some(iid) = parse_item_id(raw) else {
        return err(
            "not_owned",
            format!("item '{raw}' is not an owned artifact blueprint"),
        );
    };
    let p_str = pid.to_string();
    let bp_id = match ctx.db.items.get(iid) {
        Some(it)
            if it.owner_id.as_deref() == Some(p_str.as_str())
                && matches!(it.kind.as_deref(), Some("blueprint" | "artifact_blueprint")) =>
        {
            it.template_id.clone().unwrap_or_else(|| it.id.clone())
        }
        _ => {
            return err(
                "not_owned",
                format!("item '{raw}' is not an owned artifact blueprint"),
            );
        }
    };
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let v = Value::String(bp_id.clone());
        if !p.known_blueprints.contains(&v) {
            p.known_blueprints.push(v);
        }
    }
    ack("learn_blueprint", format!("learned blueprint {bp_id}"))
}

fn op_learn_talisman_pattern(
    pid: sim_core::PersonId,
    item_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = item_opt.map(str::trim).unwrap_or("");
    let Some(iid) = parse_item_id(raw) else {
        return err(
            "not_owned",
            format!("item '{raw}' is not an owned talisman pattern"),
        );
    };
    let p_str = pid.to_string();
    let pat_id = match ctx.db.items.get(iid) {
        Some(it)
            if it.owner_id.as_deref() == Some(p_str.as_str())
                && matches!(it.kind.as_deref(), Some("pattern" | "talisman_pattern")) =>
        {
            it.template_id.clone().unwrap_or_else(|| it.id.clone())
        }
        _ => {
            return err(
                "not_owned",
                format!("item '{raw}' is not an owned talisman pattern"),
            );
        }
    };
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let v = Value::String(pat_id.clone());
        if !p.known_talisman_patterns.contains(&v) {
            p.known_talisman_patterns.push(v);
        }
    }
    ack(
        "learn_talisman_pattern",
        format!("learned talisman pattern {pat_id}"),
    )
}

fn op_cancel_sealing_job(pid: sim_core::PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let active = p
        .sealing_job
        .as_ref()
        .is_some_and(|v| !v.is_null() && v.as_object().is_some_and(|m| !m.is_empty()));
    if !active {
        return err("no_sealing_job", "no active sealing job");
    }
    p.sealing_job = None;
    ack(
        "cancel_sealing_job",
        "cancelled active sealing job".to_owned(),
    )
}

fn op_set_talisman_guard(
    pid: sim_core::PersonId,
    item_opt: Option<&str>,
    guard_opt: Option<&str>,
    slot_index: Option<u32>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let guard_spec = guard_opt.map(str::trim).unwrap_or("");
    if guard_spec.is_empty() {
        return err("missing_guard_spec", "missing guard_spec or guard_text");
    }
    if let Some(raw) = item_opt.map(str::trim).filter(|s| !s.is_empty())
        && let Some(iid) = parse_item_id(raw)
        && let Some(it) = ctx.db.items.get_mut(iid)
    {
        it.default_guard = Some(Value::String(guard_spec.to_owned()));
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let key = format!("talisman_guard:{}", slot_index.unwrap_or(0));
        p.extras.insert(key, Value::String(guard_spec.to_owned()));
    }
    ack("set_talisman_guard", format!("set guard '{guard_spec}'"))
}

fn op_toggle_utility_talisman(
    pid: sim_core::PersonId,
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

fn op_set_phu_bao_flag(
    pid: sim_core::PersonId,
    key: &str,
    flag: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let owner_key = pid.to_string();
    let has_phu_bao = ctx
        .db
        .items_by_owner(&owner_key)
        .iter()
        .filter_map(|iid| ctx.db.items.get(*iid))
        .any(|it| it.is_phu_bao == Some(true));
    if !has_phu_bao {
        return err("no_phu_bao", "no Phù Bảo slotted");
    }
    let val = flag.unwrap_or(true);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.insert(key.to_owned(), Value::Bool(val));
    }
    ack(key, format!("{key}={val}"))
}

fn op_multi_begin(
    pid: sim_core::PersonId,
    kind_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let kind = kind_opt.map(str::trim).unwrap_or("");
    let realm = ctx.db.people.get(pid).map_or(0, |p| p.realm_index);
    if kind == "seal_phu_bao" && realm < 2 {
        return err(
            "realm_too_low",
            "Phù Bảo sealing requires Core Formation (realm 2+)",
        );
    }
    if kind.is_empty() {
        return err("invalid_multi_kind", "Missing multi-season job kind.");
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.insert(
            "multi_job".to_owned(),
            json!({"kind": kind, "step": 0, "max_steps": 4, "paused": false}),
        );
    }
    ack("multi_begin", format!("started multi-season job '{kind}'"))
}

fn op_multi_step(pid: sim_core::PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let Some(mut job) = p
        .extras
        .get(&"multi_job".to_owned())
        .and_then(Value::as_object)
        .cloned()
    else {
        return err("no_multi_run", "no active stepped multi-season run");
    };
    let step = job.get("step").and_then(Value::as_u64).unwrap_or(0) + 1;
    let max_steps = job.get("max_steps").and_then(Value::as_u64).unwrap_or(4);
    if step >= max_steps {
        p.extras.shift_remove(&"multi_job".to_owned());
        ack(
            "multi_step",
            format!("completed multi-season job ({step}/{max_steps})"),
        )
    } else {
        job.insert("step".to_owned(), json!(step));
        p.extras.insert("multi_job".to_owned(), Value::Object(job));
        ack(
            "multi_step",
            format!("stepped multi-season job ({step}/{max_steps})"),
        )
    }
}

fn op_multi_continue(pid: sim_core::PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let Some(mut job) = p
        .extras
        .get(&"multi_job".to_owned())
        .and_then(Value::as_object)
        .cloned()
    else {
        return err("no_paused_job", "no paused multi-season job to continue");
    };
    job.insert("paused".to_owned(), Value::Bool(false));
    p.extras.insert("multi_job".to_owned(), Value::Object(job));
    ack("multi_continue", "resumed multi-season job".to_owned())
}

fn op_multi_end(pid: sim_core::PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.shift_remove(&"multi_job".to_owned());
    }
    ack("multi_end", "ended multi-season job".to_owned())
}
