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

/// Known base pháp bảo designs matching `refinery.gd` / `v020_custom_forge_ref`.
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

fn consume_owned_materials(ctx: &mut ActionCtx<'_>, p_str: &str, material_ids: &[String]) -> usize {
    let mut consumed = 0usize;
    for mid in material_ids {
        if let Some(miid) = parse_item_id(mid)
            && ctx
                .db
                .items
                .get(miid)
                .is_some_and(|it| it.owner_id.as_deref() == Some(p_str))
        {
            let _ = ctx.db.remove_item(miid);
            consumed += 1;
        }
    }
    consumed
}

fn op_custom_forge(
    pid: sim_core::PersonId,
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
                .any(|b| b.get("id").and_then(sim_data::DataVal::as_str) == Some(base_id))
        });
    if !valid_base {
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
    let mat_count = consume_owned_materials(ctx, &p_str, material_ids);
    // Roll refining success odds from `gd.crafting_refining`.
    let (min_s, max_s, diff) = ctx.game_data.map_or((0.25, 0.95, 45.0), |gd| {
        let rc = &gd.crafting_refining.config;
        (
            rc.get(&"min_success".to_owned())
                .and_then(sim_data::DataVal::as_f64)
                .unwrap_or(0.25),
            rc.get(&"max_success".to_owned())
                .and_then(sim_data::DataVal::as_f64)
                .unwrap_or(0.95),
            rc.get(&"difficulty".to_owned())
                .and_then(sim_data::DataVal::as_f64)
                .unwrap_or(45.0),
        )
    });
    let ngo_tinh = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.thien_phu.as_ref())
        .map_or(50.0, |tp| tp.ngo_tinh);
    let odds = (0.60 + (ngo_tinh - diff) * 0.008 + (mat_count as f64) * 0.05).clamp(min_s, max_s);
    if f64::from(ctx.rng.randf()) > odds {
        return ack(
            "custom_forge",
            format!(
                "forging {base_id} T{clamped_tier} failed (paid {} LT)",
                quote.total_lt
            ),
        );
    }
    let raw_iid = ctx.db.alloc_id("items");
    let Some(iid) = ItemId::from_raw(raw_iid) else {
        return err("alloc_failed", "item ID allocation failed");
    };
    let mut extras = sim_core::OrdMap::new();
    let rolled_mods = roll_artifact_affixes(ctx, clamped_tier);
    if !rolled_mods.is_empty() {
        extras.insert("modifiers".to_owned(), Value::Array(rolled_mods));
    }
    let rec = ItemRecord {
        id: iid.to_string(),
        template_id: Some(base_id.to_owned()),
        name: Some(format!("Forged {base_id} T{clamped_tier}")),
        kind: Some("artifact".to_owned()),
        owner_id: Some(p_str),
        tier: Some(i64::from(clamped_tier)),
        grade: Some(0),
        qty: Some(1.0),
        value: Some(100.0 * f64::from(clamped_tier) * (1.0 + (mat_count as f64) * 0.15)),
        extras,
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
    material_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let tpl = named_opt.map(str::trim).unwrap_or("");
    let valid = !tpl.is_empty()
        && !tpl.starts_with("__")
        && ctx.game_data.is_some_and(|gd| {
            gd.named_items.get_by_key(tpl).is_some()
                || gd.crafting_diagrams.diagrams.get_by_key(tpl).is_some()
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
    let p_str = pid.to_string();
    let consumed = consume_owned_materials(ctx, &p_str, material_ids);
    let raw_iid = ctx.db.alloc_id("items");
    let Some(iid) = ItemId::from_raw(raw_iid) else {
        return err("alloc_failed", "item ID allocation failed");
    };
    let mut extras = sim_core::OrdMap::new();
    let (item_name, grade, mods) =
        if let Some(ndef) = ctx.game_data.and_then(|gd| gd.named_items.get_by_key(tpl)) {
            let m: Vec<Value> = ndef
                .modifiers
                .iter()
                .map(|md| json!({"key": md.key, "value": md.value, "scope": md.scope}))
                .collect();
            if !ndef.lore.is_empty() {
                extras.insert("lore".to_owned(), Value::String(ndef.lore.clone()));
            }
            (ndef.name.clone(), i64::from(ndef.grade.max(1)), m)
        } else {
            (tpl.to_owned(), 1, roll_artifact_affixes(ctx, clamped_tier))
        };
    if !mods.is_empty() {
        extras.insert("modifiers".to_owned(), Value::Array(mods));
    }
    let rec = ItemRecord {
        id: iid.to_string(),
        template_id: Some(tpl.to_owned()),
        named: Some(tpl.to_owned()),
        name: Some(item_name),
        kind: Some("artifact".to_owned()),
        owner_id: Some(p_str),
        tier: Some(i64::from(clamped_tier)),
        grade: Some(grade),
        qty: Some(1.0),
        value: Some(250.0 * f64::from(clamped_tier) * (1.0 + (consumed as f64) * 0.1)),
        extras,
        ..ItemRecord::default()
    };
    ctx.db.upsert_item(iid, rec);
    ack(
        "named_forge",
        format!("forged named artifact {iid} ({tpl}, consumed {consumed} mat)"),
    )
}

fn roll_artifact_affixes(ctx: &mut ActionCtx<'_>, tier: u32) -> Vec<Value> {
    let Some(gd) = ctx.game_data else {
        return Vec::new();
    };
    let affixes = &gd.items_artifacts.affixes;
    if affixes.is_empty() {
        return Vec::new();
    }
    let scale = gd
        .items_artifacts
        .affix_tier_scale
        .get(tier.saturating_sub(1) as usize)
        .copied()
        .unwrap_or(1.0);
    let idx = ctx.rng.rand_bounded(affixes.len() as u32) as usize;
    let af = &affixes[idx];
    let stat = af
        .get("stat")
        .and_then(sim_data::DataVal::as_str)
        .unwrap_or("artifact_attack_pct");
    let min_v = af
        .get("min")
        .and_then(sim_data::DataVal::as_f64)
        .unwrap_or(5.0);
    let max_v = af
        .get("max")
        .and_then(sim_data::DataVal::as_f64)
        .unwrap_or(15.0);
    let val = ((min_v + (max_v - min_v) * f64::from(ctx.rng.randf())) * scale).round();
    vec![json!({"stat": stat, "op": "add", "value": val})]
}

fn require_owned_item(
    ctx: &ActionCtx<'_>,
    pid: sim_core::PersonId,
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

fn op_artifact_upgrade(
    pid: sim_core::PersonId,
    item_opt: Option<&str>,
    action: &str,
    commission: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (iid, raw, cur_tier, cur_grade) = match require_owned_item(ctx, pid, item_opt, true) {
        Ok(v) => v,
        Err(r) => return *r,
    };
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
                it.value = Some(it.value.unwrap_or(100.0) * 1.4);
            }
            "elevate_grade" => {
                it.grade = Some((cur_grade + 1).min(3));
                it.value = Some(it.value.unwrap_or(100.0) * 1.35);
            }
            _ => {
                let mut mods = it
                    .extras
                    .get(&"modifiers".to_owned())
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
                it.extras.insert("tempered".to_owned(), Value::Bool(true));
                it.value = Some(it.value.unwrap_or(100.0) * 1.15);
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
            .all(|a| a.get("id").and_then(sim_data::DataVal::as_str) != Some(art_id))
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

fn op_attune_natal(
    pid: sim_core::PersonId,
    item_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (iid, raw, _, _) = match require_owned_item(ctx, pid, item_opt, false) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    if let Some(it) = ctx.db.items.get_mut(iid) {
        it.bound = Some(true);
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.natal_item_id = Some(iid.to_string());
    }
    ack("attune_natal", format!("attuned natal artifact {raw}"))
}

fn op_nurture(pid: sim_core::PersonId, item_opt: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let (iid, raw, _, _) = match require_owned_item(ctx, pid, item_opt, false) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let mut leveled = false;
    if let Some(it) = ctx.db.items.get_mut(iid) {
        let cur = it
            .extras
            .get(&"nurture_xp".to_owned())
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            + 10.0;
        let cur_tier = it.tier.unwrap_or(1);
        let threshold = 40.0 * (cur_tier.max(1) as f64);
        if cur >= threshold && cur_tier < 5 {
            it.extras
                .insert("nurture_xp".to_owned(), json!(cur - threshold));
            it.tier = Some(cur_tier + 1);
            it.value = Some(it.value.unwrap_or(100.0) * 1.25);
            leveled = true;
        } else {
            it.extras.insert("nurture_xp".to_owned(), json!(cur));
        }
    }
    ack(
        "nurture",
        if leveled {
            format!("nurtured {raw} to next tier")
        } else {
            format!("nurtured {raw}")
        },
    )
}

fn op_learn_scroll(
    pid: sim_core::PersonId,
    item_opt: Option<&str>,
    is_talisman: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = item_opt.map(str::trim).unwrap_or("");
    let label = if is_talisman {
        "talisman pattern"
    } else {
        "artifact blueprint"
    };
    let action = if is_talisman {
        "learn_talisman_pattern"
    } else {
        "learn_blueprint"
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

fn op_learn_blueprint(
    pid: sim_core::PersonId,
    item_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    op_learn_scroll(pid, item_opt, false, ctx)
}
fn op_learn_talisman_pattern(
    pid: sim_core::PersonId,
    item_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    op_learn_scroll(pid, item_opt, true, ctx)
}

fn op_cancel_sealing_job(pid: sim_core::PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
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

fn op_set_talisman_guard(
    pid: sim_core::PersonId,
    item_opt: Option<&str>,
    guard_opt: Option<&str>,
    slot_index: Option<u32>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let gs = guard_opt.map(str::trim).unwrap_or("");
    if gs.is_empty() {
        return err("missing_guard_spec", "missing guard_spec or guard_text");
    }
    if let Some(iid) = item_opt
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(parse_item_id)
        && let Some(it) = ctx.db.items.get_mut(iid)
    {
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

fn op_multi_begin(
    pid: sim_core::PersonId,
    kind_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let kind = kind_opt.map(str::trim).unwrap_or("");
    if kind == "seal_phu_bao" && ctx.db.people.get(pid).map_or(0, |p| p.realm_index) < 2 {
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
