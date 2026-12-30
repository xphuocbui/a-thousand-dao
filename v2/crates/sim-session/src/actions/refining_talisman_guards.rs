//! Talisman guards, unslotting, utility toggles, Phù Bảo flags, scroll learning, and natal
//! attunement (`RC14-5A-27`, `RC14-5A-57`).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, PersonRecord};

use crate::actions::{
    ActionCtx, ack, err, is_known_talisman_or_phu_bao_pattern, item_template_id, parse_item_id,
};

use super::super::VALID_UTILITY_CONTEXTS;
use super::super::refining_quotes::is_craftable_named;

const VALID_TALISMAN_GUARDS: &[&str] = &[
    "auto",
    "always",
    "hp_le_50",
    "hp_le_30",
    "hp_lt_50",
    "hp_lt_25",
    "qi_ge_25",
    "qi_ge_40",
    "qi_ge_65",
    "foe_hp_le_35",
    "cleanse_any",
    "after_6s",
    "manual",
    "own.hp_share<=0.35",
    "own.hp_share<=0.50",
    "own.qi_share<=0.50",
    "fight.time>=10",
    "foe.hp_share<=0.35",
];

fn is_valid_guard_clause(clause: &str) -> bool {
    let trimmed = clause.trim();
    if trimmed.is_empty() || trimmed.len() > 64 {
        return false;
    }
    for op in ["<=", ">=", "==", "!=", "<", ">"] {
        if let Some((lhs, rhs)) = trimmed.split_once(op) {
            let l = lhs.trim();
            let r = rhs.trim().trim_end_matches(['%', 's', 'S']).trim();
            let lhs_ok = matches!(
                l,
                "own.hp_share"
                    | "own.qi_share"
                    | "foe.hp_share"
                    | "foe.qi_share"
                    | "fight.time"
                    | "own.ward_share"
                    | "foe.ward_share"
                    | "own.debuffs"
                    | "own.stacks"
                    | "foe.stacks"
                    | "own.hp"
                    | "foe.hp"
                    | "own.qi"
                    | "foe.qi"
            );
            let rhs_ok = r.parse::<f64>().is_ok_and(f64::is_finite);
            return lhs_ok && rhs_ok;
        }
    }
    false
}

fn is_valid_talisman_guard(gs: &str) -> bool {
    if VALID_TALISMAN_GUARDS.contains(&gs) {
        return true;
    }
    if gs.len() > 192 {
        return false;
    }
    let normalized = gs.replace(" and ", " AND ").replace(" or ", " OR ");
    let mut clauses = Vec::new();
    for part in normalized.split(" AND ") {
        for sub in part.split(" OR ") {
            clauses.push(sub.trim());
        }
    }
    !clauses.is_empty() && clauses.len() <= 4 && clauses.iter().all(|c| is_valid_guard_clause(c))
}

const TALISMAN_GUARDS_KEY: &str = "combat_talisman_guards";

/// Removes slotted talisman `idx`, reindexes the remaining `slot` fields, and shifts the per-slot
/// `combat_talisman_guards` keys in lockstep (`RC15-5A-30`). Returns `false` when out of range.
pub(crate) fn remove_slotted_talisman_at(p: &mut PersonRecord, idx: usize) -> bool {
    let Some(mut list) = p
        .slotted_talismans
        .as_ref()
        .and_then(Value::as_array)
        .cloned()
    else {
        return false;
    };
    if idx >= list.len() {
        return false;
    }
    let old_guards = p
        .extras
        .get(TALISMAN_GUARDS_KEY)
        .and_then(Value::as_object)
        .cloned();
    let slot_key = |i: usize, v: &Value| {
        v.get("slot")
            .and_then(Value::as_u64)
            .unwrap_or(i as u64)
            .to_string()
    };
    let mut old_keys: Vec<String> = list
        .iter()
        .enumerate()
        .map(|(i, v)| slot_key(i, v))
        .collect();
    list.remove(idx);
    old_keys.remove(idx);
    let mut guards = serde_json::Map::new();
    for (i, v) in list.iter_mut().enumerate() {
        if let Some(gv) = old_guards.as_ref().and_then(|m| m.get(&old_keys[i])) {
            guards.insert(i.to_string(), gv.clone());
        }
        if let Some(obj) = v.as_object_mut() {
            obj.insert("slot".to_owned(), json!(i));
        }
    }
    p.slotted_talismans = Some(Value::Array(list));
    if old_guards.is_some() {
        if guards.is_empty() {
            p.extras.shift_remove(TALISMAN_GUARDS_KEY);
        } else {
            p.extras
                .insert(TALISMAN_GUARDS_KEY.to_owned(), Value::Object(guards));
        }
    }
    true
}

/// Empties the combat-talisman pouch together with its per-slot guards (`RC15-5A-30`).
pub(crate) fn clear_slotted_talismans(p: &mut PersonRecord) {
    p.slotted_talismans = Some(Value::Array(Vec::new()));
    p.extras.shift_remove(TALISMAN_GUARDS_KEY);
}

/// Removes every slotted talisman matched by `pred`; returns whether any was removed.
fn remove_slotted_matching(p: &mut PersonRecord, pred: impl Fn(&Value) -> bool) -> bool {
    let mut removed = false;
    while let Some(idx) = p
        .slotted_talismans
        .as_ref()
        .and_then(Value::as_array)
        .and_then(|l| l.iter().position(&pred))
    {
        removed |= remove_slotted_talisman_at(p, idx);
    }
    removed
}

pub(in crate::actions::refining) fn is_item_equipped(p: &PersonRecord, item_id: &str) -> bool {
    match p.equipped.as_ref() {
        Some(Value::Array(a)) => a.iter().any(|v| v.as_str() == Some(item_id)),
        Some(Value::Object(m)) => m.values().any(|v| v.as_str() == Some(item_id)),
        _ => false,
    }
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
                && it.lost != Some(true)
                && it.qty.unwrap_or(1.0) > 0.0
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && (!must_be_artifact || it.kind.as_deref() == Some("artifact")) =>
        {
            Ok((
                iid,
                raw.to_owned(),
                it.tier.unwrap_or(0),
                it.grade.unwrap_or(0),
            ))
        }
        _ => Err(Box::new(err(
            "not_owned",
            format!("{label} '{raw}' is not owned"),
        ))),
    }
}

/// Attunes an equipped combat artifact as Natal Treasure (`RC14-5A-27`: also serves `nurture` alias).
pub(in crate::actions::refining) fn op_attune_natal(
    pid: PersonId,
    item_opt: Option<&str>,
    verb: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (iid, raw, _, _) = match require_owned_item(ctx, pid, item_opt, true) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let has_stats = ctx.db.items.get(iid).is_some_and(|it| {
        it.attack.unwrap_or(0.0) > 0.0
            || it.defense.unwrap_or(0.0) > 0.0
            || it.affixes.is_some()
            || it.modifiers.is_some()
            || it.arts.is_some()
    });
    if !has_stats {
        return err(
            "no_combat_stats",
            "Only combat-capable artifacts may be attuned as a natal treasure.",
        );
    }
    let Some(p) = ctx.db.people.get(pid) else {
        return err("no_player", "character missing");
    };
    if !is_item_equipped(p, &raw) {
        return err(
            "not_equipped",
            "Equip the artifact before attuning it as natal.",
        );
    }
    if p.natal_item_id.as_deref() == Some(raw.as_str()) {
        return err(
            "already_attuned",
            "That artifact is already attuned as your natal treasure.",
        );
    }
    let next_season = match crate::actions::refining::check_refining_season_budget(ctx, pid, 1.0) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    if let Some(it) = ctx.db.items.get_mut(iid) {
        it.bound = Some(true);
    }
    let abs_s = ctx.abs_season();
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.natal_item_id = Some(iid.to_string());
        p.natal_seasons = Some(0.0);
        p.natal_base_seasons = Some(0);
        p.natal_anchor_season = Some(abs_s);
        p.natal_paused = Some(false);
        // IC-W15-M3-INT-02: the season ticker skips the season an attunement was made in.
        p.extras
            .insert("natal_attuned_this_season".to_owned(), json!(abs_s));
    }
    crate::actions::commit_season_budget(ctx, pid, next_season);
    super::super::refining_outcomes::ack_natal(verb, &raw, ctx.db.items.get(iid))
}

pub(in crate::actions::refining) fn op_learn_scroll(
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
    let (id_val, qty) = match ctx.db.items.get(iid) {
        Some(it)
            if it.owner_id.as_deref() == Some(p_str.as_str())
                && !it.reserved.unwrap_or(false)
                && !it.consigned.unwrap_or(false)
                && it.lost != Some(true)
                && it.qty.unwrap_or(0.0) > 0.0
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && if is_talisman {
                    matches!(it.kind.as_deref(), Some("pattern" | "talisman_pattern"))
                } else {
                    matches!(it.kind.as_deref(), Some("blueprint" | "artifact_blueprint"))
                } =>
        {
            let tpl = item_template_id(it);
            (
                if tpl.is_empty() {
                    it.id.clone()
                } else {
                    tpl.to_owned()
                },
                it.qty.unwrap_or(1.0),
            )
        }
        _ => return err("not_owned", format!("item '{raw}' is not an owned {label}")),
    };
    if let Some(gd) = ctx.game_data {
        if is_talisman {
            if !is_known_talisman_or_phu_bao_pattern(gd, &id_val) {
                return err("unknown_pattern", format!("Unknown pattern '{id_val}'."));
            }
        } else {
            let Some(ndef) = gd.named_items.get_by_key(&id_val) else {
                return err(
                    "unknown_blueprint",
                    format!("Unknown blueprint '{id_val}'."),
                );
            };
            if !is_craftable_named(gd, ndef) {
                return err(
                    "not_craftable",
                    "Unique or non-craftable artifacts cannot be learned as blueprints.",
                );
            }
        }
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let v = Value::String(id_val.clone());
        let list = if is_talisman {
            &mut p.known_talisman_patterns
        } else {
            &mut p.known_blueprints
        };
        if list.contains(&v) {
            return err("already_known", format!("You already know '{id_val}'."));
        }
        list.push(v);
    }
    if qty <= 1.0 {
        let _ = ctx.db.remove_item(iid);
    } else if let Some(it) = ctx.db.items.get_mut(iid) {
        it.qty = Some(qty - 1.0);
    }
    crate::codex_discovery::note_recipe(ctx.session, ctx.db, &id_val);
    ack(action, format!("learned {label} {id_val}"))
}

pub(in crate::actions::refining) fn op_set_talisman_guard(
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
    if !is_valid_talisman_guard(gs) {
        return err(
            "invalid_guard_spec",
            format!("Invalid talisman guard '{gs}'."),
        );
    }
    // RC16-5A-21 (`game_session.gd:5321-5331`): validate slotted membership & bounds BEFORE
    // mutating `it.default_guard` or `p.extras["combat_talisman_guards"]`.
    let clean_item = item_opt.map(str::trim).filter(|s| !s.is_empty());
    let (mut is_pb, mut target_iid, mut target_id) = (false, None, None);
    if let Some(raw) = clean_item {
        let Some(iid) = parse_item_id(raw) else {
            return err("not_owned", format!("item '{raw}' is not owned"));
        };
        let p_str = pid.to_string();
        let Some(it) = ctx.db.items.get(iid).filter(|i| {
            i.owner_id.as_deref() == Some(p_str.as_str())
                && (i.is_phu_bao == Some(true)
                    || i.kind.as_deref().is_some_and(|k| k.contains("talisman")))
                && i.qty.unwrap_or(0.0) > 0.0
                && !i.reserved.unwrap_or(false)
                && !i.consigned.unwrap_or(false)
                && i.lost != Some(true)
                && i.extras.get("destroyed_year").is_none_or(Value::is_null)
        }) else {
            return err(
                "not_owned",
                format!("talisman '{raw}' is not owned or unavailable"),
            );
        };
        is_pb = it.is_phu_bao == Some(true);
        target_iid = Some(iid);
        target_id = Some(iid.to_string());
    }
    let Some(p_snap) = ctx.db.people.get(pid) else {
        return err("no_player", "character missing");
    };
    if is_pb {
        let slotted = p_snap.slotted_phu_bao.as_ref().is_some_and(|pb| {
            pb.get("item_id").and_then(Value::as_str) == target_id.as_deref()
                || pb.as_str() == target_id.as_deref()
        });
        if !slotted {
            return err(
                "not_slotted",
                "Phù Bảo must be slotted before changing its guard.",
            );
        }
        if let Some(iid) = target_iid
            && let Some(it) = ctx.db.items.get_mut(iid)
        {
            it.default_guard = Some(Value::String(gs.to_owned()));
        }
        if let Some(p) = ctx.db.people.get_mut(pid)
            && let Some(Value::Object(pb)) = p.slotted_phu_bao.as_mut()
        {
            pb.insert(
                "guard_spec".to_owned(),
                Value::Array(vec![Value::String(gs.to_owned())]),
            );
        }
        return ack("set_talisman_guard", format!("set Phù Bảo guard '{gs}'"));
    }
    let slotted_list = p_snap.slotted_talismans.as_ref().and_then(Value::as_array);
    let resolved_slot = if let Some(ref tid) = target_id {
        let found = slotted_list.and_then(|arr| {
            arr.iter().enumerate().find_map(|(idx, v)| {
                let m = v.get("item_id").and_then(Value::as_str) == Some(tid.as_str())
                    || v.as_str() == Some(tid.as_str());
                m.then(|| {
                    v.get("slot")
                        .and_then(Value::as_u64)
                        .map_or(idx as u32, |s| s as u32)
                })
            })
        });
        if found.is_none() {
            return err(
                "not_slotted",
                format!("Talisman '{tid}' is not currently slotted."),
            );
        }
        found
    } else if let Some(sidx) = slot_index {
        let valid_slot = slotted_list.is_some_and(|arr| {
            (sidx as usize) < arr.len()
                || arr
                    .iter()
                    .any(|v| v.get("slot").and_then(Value::as_u64) == Some(u64::from(sidx)))
        });
        if !valid_slot {
            return err(
                "not_slotted",
                format!("No talisman slotted at slot {sidx}."),
            );
        }
        Some(sidx)
    } else {
        return err(
            "missing_target",
            "Specify an item_id or slot_index to set a talisman guard.",
        );
    };
    if let Some(iid) = target_iid
        && let Some(it) = ctx.db.items.get_mut(iid)
    {
        it.default_guard = Some(Value::String(gs.to_owned()));
    }
    if let Some(sidx) = resolved_slot
        && let Some(p) = ctx.db.people.get_mut(pid)
    {
        let mut guards = p
            .extras
            .get(TALISMAN_GUARDS_KEY)
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        guards.insert(sidx.to_string(), Value::String(gs.to_owned()));
        p.extras
            .insert(TALISMAN_GUARDS_KEY.to_owned(), Value::Object(guards));
    }
    ack("set_talisman_guard", format!("set guard '{gs}'"))
}

pub(in crate::actions::refining) fn op_unslot_talisman(
    pid: PersonId,
    pattern_opt: Option<&str>,
    item_opt: Option<&str>,
    slot_index: Option<u32>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let clean_item = item_opt.map(str::trim).filter(|s| !s.is_empty());
    let clean_pat = pattern_opt.map(str::trim).filter(|s| !s.is_empty());
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    if let Some(tid) = clean_item {
        if p.slotted_phu_bao.as_ref().is_some_and(|pb| {
            pb.get("item_id").and_then(Value::as_str) == Some(tid) || pb.as_str() == Some(tid)
        }) {
            p.slotted_phu_bao = None;
            return ack("unslot_talisman", format!("unslotted Phù Bảo {tid}"));
        }
        if remove_slotted_matching(p, |v| {
            v.get("item_id").and_then(Value::as_str) == Some(tid)
                || v.get("id").and_then(Value::as_str) == Some(tid)
                || v.as_str() == Some(tid)
        }) {
            return ack("unslot_talisman", format!("unslotted talisman {tid}"));
        }
        return err(
            "not_slotted",
            format!("Talisman '{tid}' is not currently slotted."),
        );
    }
    if let Some(sidx) = slot_index {
        let pos = p
            .slotted_talismans
            .as_ref()
            .and_then(Value::as_array)
            .and_then(|list| {
                list.iter()
                    .position(|v| v.get("slot").and_then(Value::as_u64) == Some(u64::from(sidx)))
                    .or_else(|| ((sidx as usize) < list.len()).then_some(sidx as usize))
            });
        let Some(pos) = pos else {
            return err(
                "not_slotted",
                format!("No talisman slotted at slot {sidx}."),
            );
        };
        remove_slotted_talisman_at(p, pos);
        return ack("unslot_talisman", format!("unslotted talisman slot {sidx}"));
    }
    if let Some(pat) = clean_pat {
        if (pat == "phu_bao"
            || p.slotted_phu_bao
                .as_ref()
                .is_some_and(|pb| pb.get("template_id").and_then(Value::as_str) == Some(pat)))
            && p.slotted_phu_bao.is_some()
        {
            p.slotted_phu_bao = None;
            return ack("unslot_talisman", format!("unslotted Phù Bảo ({pat})"));
        }
        if remove_slotted_matching(p, |v| {
            v.get("template_id").and_then(Value::as_str) == Some(pat) || v.as_str() == Some(pat)
        }) {
            return ack("unslot_talisman", format!("unslotted talisman {pat}"));
        }
        return err(
            "not_slotted",
            format!("Talisman '{pat}' is not currently slotted."),
        );
    }
    if p.slotted_phu_bao.is_none()
        && p.slotted_talismans
            .as_ref()
            .and_then(Value::as_array)
            .is_none_or(Vec::is_empty)
    {
        return err("not_slotted", "No talisman is currently slotted.");
    }
    p.slotted_phu_bao = None;
    clear_slotted_talismans(p);
    ack("unslot_talisman", "unslotted all talismans".to_owned())
}

fn utility_talisman_ack_msg(context: &str, enabled: bool) -> String {
    let label = match context {
        "breakthrough" => "Breakthrough",
        "event" => "Event",
        "travel" => "Travel",
        "evade" => "Evade",
        "conceal" => "Conceal",
        _ => "Utility",
    };
    let state = if enabled { "Active" } else { "Standby" };
    format!("{label} utility talisman set to {state}.")
}

fn phu_bao_flag_ack_msg(key: &str, enabled: bool) -> String {
    let label = match key {
        "phu_bao_blind_auto_arm" => "Phù Bảo blind auto-arm",
        "phu_bao_safety_latch" => "Phù Bảo safety latch",
        _ => "Phù Bảo setting",
    };
    let state = if enabled { "enabled" } else { "disabled" };
    format!("{label} {state}.")
}

pub(in crate::actions::refining) fn op_toggle_utility_talisman(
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
    // RC16-5A-05 (`game_session.gd:5081-5182`): `"breakthrough"` and `"travel"` utility
    // talismans cannot be toggled while a blocking event is pending.
    if context != "event"
        && crate::actions::story::has_real_pending_event(&ctx.session.pending_event)
    {
        return err("event_waiting", crate::actions::guards::EVENT_WAITING_MSG);
    }
    if !flag.unwrap_or(true) {
        if let Some(p) = ctx.db.people.get_mut(pid) {
            p.extras
                .shift_remove(&format!("utility_talisman:{context}"));
            p.extras
                .shift_remove(&format!("utility_talisman_item:{context}"));
        }
        return ack(
            "toggle_utility_talisman",
            utility_talisman_ack_msg(context, false),
        );
    }
    let Some(p) = ctx.db.people.get(pid) else {
        return err("no_player", "character missing");
    };
    if context == "breakthrough"
        && (p.talisman_used.unwrap_or(false)
            || p.extras
                .get(&format!("breakthrough_talisman_used:{}", p.realm_index))
                .and_then(Value::as_bool)
                == Some(true))
    {
        return err(
            "talisman_used",
            "A breakthrough talisman was already used this realm.",
        );
    }
    if context == "event"
        && !crate::actions::story::has_real_pending_event(&ctx.session.pending_event)
    {
        return err(
            "no_pending_event",
            "No active event requires a utility talisman.",
        );
    }
    if context == "travel"
        && p.extras
            .get("travel_job")
            .and_then(|tj| tj.get("teleport")?.as_bool())
            == Some(true)
    {
        return err(
            "already_teleporting",
            "Travel talismans cannot be toggled during teleportation.",
        );
    }
    let Some(raw) = item_opt.map(str::trim).filter(|s| !s.is_empty()) else {
        return err(
            "missing_talisman",
            "Enabling a utility talisman requires an owned talisman item_id.",
        );
    };
    let Some(iid) = parse_item_id(raw) else {
        return err("not_owned", format!("talisman '{raw}' is not owned"));
    };
    let p_str = pid.to_string();
    let Some(it) = ctx.db.items.get(iid).filter(|i| {
        i.owner_id.as_deref() == Some(p_str.as_str())
            && i.kind.as_deref() == Some("talisman")
            && i.is_phu_bao != Some(true)
            && i.qty.unwrap_or(0.0) > 0.0
            && !i.reserved.unwrap_or(false)
            && !i.consigned.unwrap_or(false)
            && i.lost != Some(true)
            && i.extras.get("destroyed_year").is_none_or(Value::is_null)
    }) else {
        return err("not_owned", format!("talisman '{raw}' is not owned"));
    };
    let tpl = item_template_id(it);
    if context == "breakthrough" && tpl != "pha_canh" {
        return err(
            "wrong_talisman_context",
            "Breakthrough context requires an owned Phá Cảnh Phù (pha_canh).",
        );
    }
    if let Some(gd) = ctx.game_data
        && let Some(tdef) = gd.crafting_talismans.talismans.get_by_key(tpl)
    {
        let uk = tdef
            .fields
            .get("use")
            .or_else(|| tdef.fields.get("use_kind"))
            .or_else(|| tdef.fields.get("context"))
            .and_then(DataVal::as_str)
            .unwrap_or("");
        let ok = match context {
            "breakthrough" => tpl == "pha_canh" || uk == "breakthrough",
            "evade" => uk == "evade",
            "conceal" => uk == "conceal",
            "travel" => matches!(uk, "travel" | "conceal"),
            "event" => matches!(uk, "evade" | "conceal" | "event"),
            _ => uk == context,
        };
        if !ok {
            return err(
                "wrong_talisman_context",
                format!("Talisman '{tpl}' cannot be armed for '{context}'."),
            );
        }
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras
            .insert(format!("utility_talisman:{context}"), Value::Bool(true));
        p.extras.insert(
            format!("utility_talisman_item:{context}"),
            Value::String(iid.to_string()),
        );
    }
    ack(
        "toggle_utility_talisman",
        utility_talisman_ack_msg(context, true),
    )
}

pub(in crate::actions::refining) fn op_set_phu_bao_flag(
    pid: PersonId,
    key: &str,
    flag: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let p_str = pid.to_string();
    let pb_iid = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.slotted_phu_bao.as_ref()?.get("item_id")?.as_str())
        .filter(|s| !s.is_empty())
        .and_then(parse_item_id)
        .filter(|&iid| {
            ctx.db.items.get(iid).is_some_and(|it| {
                it.owner_id.as_deref() == Some(p_str.as_str())
                    && it.is_phu_bao == Some(true)
                    && it.charges.unwrap_or(0.0) > 0.0
                    && !it.reserved.unwrap_or(false)
                    && !it.consigned.unwrap_or(false)
                    && it.lost != Some(true)
                    && it.extras.get("destroyed_year").is_none_or(Value::is_null)
            })
        });
    let Some(pb_iid) = pb_iid else {
        return err("no_phu_bao", "no valid Phù Bảo slotted");
    };
    let val = flag.unwrap_or(true);
    if key == "phu_bao_blind_auto_arm" {
        if let Some(it) = ctx.db.items.get_mut(pb_iid) {
            it.blind_auto_arm = Some(val);
            it.extras
                .insert("blind_auto_arm".to_owned(), Value::Bool(val));
        }
        if let Some(p) = ctx.db.people.get_mut(pid)
            && let Some(Value::Object(slot)) = p.slotted_phu_bao.as_mut()
        {
            slot.insert("blind_auto_arm".to_owned(), Value::Bool(val));
        }
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.insert(key.to_owned(), Value::Bool(val));
    }
    ack(key, phu_bao_flag_ack_msg(key, val))
}
