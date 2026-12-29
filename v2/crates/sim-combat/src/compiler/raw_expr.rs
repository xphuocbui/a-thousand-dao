//! Raw authored JSON compilers for conditions, actions, effects, counters, states,
//! overrides, and arts (`build_compiler.hpp:680-2650`).

use serde_json::Value;
use sim_core::gmath;

use super::pack_expr::{
    j_bool, j_f64, j_i64, j_str, unpack_filter_key, unpack_status_spec, val_as_f64_or_bool,
};
pub use super::raw_art::{
    RawArtOpts, compile_raw_art_json, compile_raw_counter, compile_raw_effect,
    compile_raw_override, compile_raw_state,
};
use super::vocab::{
    compile_raw_read, is_filter_key, is_next_cost_filter_key, is_temp_mod_filter_key,
    parse_event_id, parse_mod_key, parse_raw_op, parse_verb_id,
};
use super::{index_of_name, parse_kind_is_buff, parse_side_foe, req_vocab_idx};
use crate::types::{
    ActionDef, CondDef, Constants, EventId, FireArtWhich, LastActWindowSpec, ModKV, ModKeyId,
    TimerWhich, VerbId, WindowHit, fnv1a_64_nz,
};

/// Compiles a raw condition JSON object (`build_compiler.hpp::compile_raw_cond`).
pub fn compile_raw_cond(k: &Constants, cv: &Value) -> Result<CondDef, String> {
    if !cv.is_object() {
        return Err("condition must be a Dictionary".to_owned());
    }
    if let Some(any_v) = cv.get("any") {
        let arr = any_v
            .as_array()
            .ok_or_else(|| "any condition must have Array".to_owned())?;
        let mut any = Vec::with_capacity(arr.len());
        for elem in arr {
            any.push(compile_raw_cond(k, elem)?);
        }
        return Ok(CondDef {
            is_any: true,
            any,
            ..CondDef::default()
        });
    }
    let read = compile_raw_read(k, j_str(cv, "read"))?;
    let op_s = cv.get("op").and_then(Value::as_str).unwrap_or(">=");
    let op = parse_raw_op(op_s).ok_or_else(|| format!("unknown op {op_s}"))?;
    Ok(CondDef {
        read,
        op,
        value: j_f64(cv, "value", 0.0),
        ..CondDef::default()
    })
}

/// Compiles a raw condition list JSON array.
pub fn compile_raw_conds(k: &Constants, arr: &Value) -> Result<Vec<CondDef>, String> {
    let Some(items) = arr.as_array() else {
        return Ok(Vec::new());
    };
    let mut out = Vec::with_capacity(items.len());
    for elem in items {
        out.push(compile_raw_cond(k, elem)?);
    }
    Ok(out)
}

/// Canonical payload keys per verb (`None` for `Mod`/`Cull` which validate separately).
fn allowed_action_keys(verb: VerbId) -> Option<&'static [&'static str]> {
    Some(match verb {
        VerbId::Mod | VerbId::Cull => return None,
        VerbId::GainQi => &["of", "share"],
        VerbId::Heal => &["of", "share", "body_shield", "ignore_taken"],
        VerbId::FreeHit => &["c", "dtype", "pass_shields", "outside_budget"],
        VerbId::Stacks => &["el", "n", "for", "side", "kind", "mark", "is_companion"],
        VerbId::Status => &[
            "id",
            "stacks",
            "chance",
            "dur",
            "cap",
            "layer",
            "tag",
            "crossing",
            "no_lockout",
            "every",
            "cleanse_resist",
            "dur_stack",
            "dtype",
            "extra",
            "side",
        ],
        VerbId::Cleanse => &["status", "curses", "n", "el"],
        VerbId::Refund => &["share"],
        VerbId::BurnQi => &["of", "share", "to_self"],
        VerbId::Shield => &["refill", "body"],
        VerbId::SelfHit | VerbId::LastAct => &["c", "dtype"],
        VerbId::Emit => &["event"],
        VerbId::Counter => &["side", "tag", "id", "add", "set"],
        VerbId::Bank => &[],
        VerbId::Timer => &["side", "by", "which"],
        VerbId::State => &["set", "toggle"],
        VerbId::Summon => &["c", "cd", "for", "dtype"],
        VerbId::FireArt => &["which", "share", "filter"],
        VerbId::Consume => &["el", "side", "kind", "n", "per", "then"],
        VerbId::Strip => &["n", "el", "steal", "as_status"],
        VerbId::Refresh => &["side", "kind", "el", "hold", "at_least"],
        VerbId::Protect => &["el", "for_first", "swap_buff"],
        VerbId::StoreDamage => &["share", "every"],
        VerbId::ReturnDamage => &["share", "dtype"],
        VerbId::RefuseDown => &["hp_share"],
        VerbId::StopClock => &["side", "seconds"],
        VerbId::LastActWindow => &["seconds", "every", "spend", "hits"],
        VerbId::BurnPill => &["stacks_per_grade", "for", "belt_effect", "value"],
        VerbId::BurnLife => &["share", "years"],
        VerbId::MoveOwnDebuffs => &["pay_per_stack", "n"],
        VerbId::Meter => &["id", "success", "failure"],
        VerbId::WardGrow => &["of", "share", "past_peak"],
        VerbId::ReleaseWard => &["consume", "more_per_stack", "dtype"],
        VerbId::Decoy => &["n"],
        VerbId::GroundTag => &["tag", "for", "cost_qi_share"],
        VerbId::SwapLoadout => &["min_cd"],
        VerbId::RemoveArt => &["min_cd", "slot", "refund_qi_share"],
        VerbId::CopyFoeArt => &["dmg_mult", "half_first_cd", "free_cost_cap", "lock_one"],
        VerbId::PayHp => &["share", "of"],
    })
}

/// Rejects unknown payload keys in a raw action dict so typos/non-canonical fields
/// cannot silently compile into zero-op actions.
fn check_allowed_keys(verb_s: &str, arg: &Value, allowed: &[&str]) -> Result<(), String> {
    if let Some(obj) = arg.as_object() {
        for key in obj.keys() {
            if !allowed.contains(&key.as_str()) {
                return Err(format!("action {verb_s}: unknown payload key '{key}'"));
            }
        }
    }
    Ok(())
}

/// Validates share/fraction bounds for modifier keys consumed as ratios in `[0, 1]` or `[-1, 1]`.
pub fn validate_mod_share_bounds(mk: ModKeyId, mv: f64) -> Result<(), String> {
    if !mv.is_finite() {
        return Err(format!("mod {mk:?} must be finite"));
    }
    match mk {
        ModKeyId::CostRed
        | ModKeyId::HpCostRed
        | ModKeyId::Regen
        | ModKeyId::HRegen
        | ModKeyId::ShieldDecayRate
        | ModKeyId::MaxHitHpShare
        | ModKeyId::HealCap
        | ModKeyId::ShieldHold
            if mv.abs() > 1.0 =>
        {
            return Err(format!(
                "mod {mk:?} must be a share in [-1.0, 1.0] (got {mv})"
            ));
        }
        ModKeyId::Bypass
        | ModKeyId::ShieldFloor
        | ModKeyId::BodyStopsChaos
        | ModKeyId::BodyStopsSoul
        | ModKeyId::BatchDecayShare
        | ModKeyId::CompanionSink
        | ModKeyId::CleanseResist
        | ModKeyId::SweepWards
        | ModKeyId::DamageStaggerPct
        | ModKeyId::CompanionToPlayerPct
        | ModKeyId::CritCapTo
            if !(0.0..=1.0).contains(&mv) =>
        {
            return Err(format!(
                "mod {mk:?} must be a share in [0.0, 1.0] (got {mv})"
            ));
        }
        ModKeyId::NextArtCost if !(0.0..=2.0).contains(&mv) => {
            return Err(format!(
                "mod NextArtCost must be a multiplier in [0.0, 2.0] (got {mv})"
            ));
        }
        _ => {}
    }
    Ok(())
}

/// Compiles a single raw `{ verb: arg }` action JSON object (`build_compiler.hpp::compile_raw_action`).
pub fn compile_raw_action(
    k: &Constants,
    av: &Value,
    mut bool_mod_indices_out: Option<&mut Vec<usize>>,
) -> Result<ActionDef, String> {
    let obj = av
        .as_object()
        .ok_or_else(|| "action must be a Dictionary".to_owned())?;
    if obj.len() != 1 {
        return Err("one verb per action".to_owned());
    }
    let (verb_s, arg) = obj.iter().next().ok_or_else(|| "empty action".to_owned())?;
    let verb =
        parse_verb_id(verb_s).ok_or_else(|| format!("action {verb_s} is not in the engine"))?;
    let mut out = ActionDef {
        verb,
        ..ActionDef::default()
    };
    let has_arg_dict = arg.is_object();
    if let Some(allowed) = allowed_action_keys(verb) {
        check_allowed_keys(verb_s, arg, allowed)?;
    }
    match verb {
        VerbId::Mod => {
            let mobj = arg
                .as_object()
                .ok_or_else(|| "mod action requires Dictionary arg".to_owned())?;
            for (ks, v) in mobj {
                if ks == "for" {
                    out.mod_dur = if v.is_null() {
                        0.0
                    } else {
                        v.as_f64().unwrap_or(0.0)
                    };
                } else if ks == "stack" {
                    out.mod_stack = v.as_bool().unwrap_or(false);
                } else if is_filter_key(ks) {
                    unpack_filter_key(k, ks, v, out.mod_filt_mut())?;
                    if is_temp_mod_filter_key(ks) {
                        unpack_filter_key(k, ks, v, out.temp_mod_filt_mut())?;
                    }
                    if is_next_cost_filter_key(ks) {
                        unpack_filter_key(k, ks, v, out.next_cost_filt_mut())?;
                    }
                } else {
                    let mk = parse_mod_key(ks)
                        .ok_or_else(|| format!("mod key {ks} is not in the engine"))?;
                    let mv = val_as_f64_or_bool(v);
                    validate_mod_share_bounds(mk, mv)?;
                    if mk == ModKeyId::NextArtCost {
                        out.has_next_art_cost = true;
                        out.next_art_cost = mv;
                    } else if mk == ModKeyId::SoulReflect {
                        out.has_soul_reflect = true;
                        out.soul_reflect = mv;
                    } else if mk == ModKeyId::CurseReflect {
                        out.has_curse_reflect = true;
                        out.curse_reflect = mv;
                    }
                    if v.is_boolean()
                        && let Some(ref mut bp) = bool_mod_indices_out
                    {
                        bp.push(out.mod_entries.len());
                    }
                    out.mod_entries.push(ModKV { key: mk, val: mv });
                }
            }
            if out
                .mod_entries
                .iter()
                .any(|kv| kv.key == ModKeyId::ShieldNoWear && kv.val > 0.0)
                && out.mod_dur <= 0.0
                && !out.mod_filt.as_deref().is_some_and(|fl| fl.has_any)
            {
                return Err(
                    "shield_no_wear requires a filter (e.g. dtype/kind) or finite `for` duration; use `shield_decay_rate` for permanent wear reduction"
                        .to_owned(),
                );
            }
            if !out.has_next_art_cost {
                out.next_cost_filt = None;
            }
        }
        VerbId::GainQi => {
            out.of_amount = j_str(arg, "of") == "amount";
            out.share = j_f64(arg, "share", 0.0);
        }
        VerbId::Heal => {
            out.of_amount = j_str(arg, "of") == "amount";
            out.share = j_f64(arg, "share", 0.0);
            out.body_shield = j_bool(arg, "body_shield", false);
            out.ignore_taken = j_bool(arg, "ignore_taken", false);
        }
        VerbId::FreeHit => {
            out.c = j_f64(arg, "c", 0.0);
            let dt_s = arg.get("dtype").and_then(Value::as_str).unwrap_or("phys");
            if dt_s == "same" {
                out.dtype_same = true;
                out.dtype = k.dt_phys;
            } else {
                let dt = index_of_name(&k.dt_names, dt_s);
                if dt < 0 {
                    return Err(format!("free_hit dtype {dt_s} invalid"));
                }
                out.dtype = dt;
            }
            out.pass_shields = j_bool(arg, "pass_shields", false);
            out.outside_budget = j_bool(arg, "outside_budget", false);
        }
        VerbId::Stacks => {
            let el_s = arg
                .get("el")
                .and_then(Value::as_str)
                .ok_or_else(|| "stacks missing el".to_owned())?;
            out.el = index_of_name(&k.el_names, el_s);
            if out.el < 0 {
                return Err(format!("stacks element {el_s} invalid"));
            }
            out.n = j_f64(arg, "n", 0.0);
            if let Some(fv) = arg.get("for").filter(|x| !x.is_null()) {
                out.has_dur = true;
                out.dur = fv.as_f64().unwrap_or(0.0);
            }
            out.side_foe = parse_side_foe(arg, "foe", "stacks action")?;
            if let Some(ks) = arg.get("kind").and_then(Value::as_str) {
                match ks {
                    "buff" => {
                        out.has_kind = true;
                        out.kind_is_buff = true;
                    }
                    "debuff" => {
                        out.has_kind = true;
                        out.kind_is_buff = false;
                    }
                    _ => return Err(format!("stacks unknown kind: {ks}")),
                }
            }
            if let Some(ms) = arg.get("mark").and_then(Value::as_str) {
                out.mark_tag = k.intern_tag(ms);
            }
            out.is_companion = j_bool(arg, "is_companion", false);
        }
        VerbId::Status => {
            out.status_spec = Some(Box::new(unpack_status_spec(k, arg, true)?));
            out.side_foe = parse_side_foe(arg, "foe", "status action")?;
        }
        VerbId::Cleanse => {
            if let Some(ss) = arg
                .get("status")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                let sid = super::index_of_status(k, ss);
                if sid < 0 {
                    return Err(format!("cleanse unknown status: {ss}"));
                }
                out.cleanse_sid = sid;
            }
            out.cleanse_curses = if has_arg_dict {
                j_f64(arg, "curses", 0.0)
            } else {
                0.0
            };
            out.n = if has_arg_dict {
                j_f64(arg, "n", 1.0)
            } else {
                1.0
            };
            out.el = -1;
            if let Some(es) = arg
                .get("el")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                out.el = req_vocab_idx(&k.el_names, es, "cleanse unknown element")?;
            }
        }
        VerbId::Refund => out.share = j_f64(arg, "share", 1.0),
        VerbId::BurnQi => {
            out.of_amount = arg.get("of").and_then(Value::as_str).unwrap_or("amount") == "amount";
            out.share = j_f64(arg, "share", 0.0);
            out.to_self = j_f64(arg, "to_self", 0.0);
        }
        VerbId::Shield => {
            if let Some(rv) = arg.get("refill").filter(|x| !x.is_null()) {
                out.has_refill = true;
                out.refill = rv.as_f64().unwrap_or(0.0);
            }
            out.body = j_f64(arg, "body", 0.0);
        }
        VerbId::SelfHit => {
            out.c = j_f64(arg, "c", 0.0);
            let dt_s = arg.get("dtype").and_then(Value::as_str).unwrap_or("phys");
            out.dtype = req_vocab_idx(&k.dt_names, dt_s, "self_hit unknown dtype")?;
        }
        VerbId::Emit => {
            let ev_s = arg
                .get("event")
                .and_then(Value::as_str)
                .ok_or_else(|| "emit missing event".to_owned())?;
            out.emit_event = parse_event_id(ev_s)
                .filter(|&e| e != EventId::Always)
                .ok_or_else(|| format!("emit unknown event: {ev_s}"))?;
        }
        VerbId::Counter => {
            out.side_foe = parse_side_foe(arg, "own", "counter action")?;
            out.own_counter_idx = -1;
            let tag_s = j_str(arg, "tag");
            if tag_s == "growing" {
                out.by_growing = true;
            } else {
                if !tag_s.is_empty() {
                    return Err(format!("counter unknown tag: {tag_s}"));
                }
                let cid = arg
                    .get("id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "counter missing id".to_owned())?;
                out.cid_hash = fnv1a_64_nz(cid);
            }
            out.add_val = j_f64(arg, "add", 1.0);
            if let Some(sv) = arg.get("set").filter(|x| !x.is_null()) {
                out.has_set = true;
                out.set_val = sv.as_f64().unwrap_or(0.0);
            }
        }
        VerbId::Bank => {}
        VerbId::Timer => {
            out.side_foe = if has_arg_dict {
                parse_side_foe(arg, "own", "timer action")?
            } else {
                false
            };
            out.by = if has_arg_dict {
                j_f64(arg, "by", 0.0)
            } else {
                0.0
            };
            out.timer_which = match if has_arg_dict {
                arg.get("which").and_then(Value::as_str).unwrap_or("all")
            } else {
                "all"
            } {
                "all" => TimerWhich::All,
                "others" => TimerWhich::Others,
                "longest" => TimerWhich::Longest,
                "next" => TimerWhich::Next,
                other => return Err(format!("timer unknown which: {other}")),
            };
        }
        VerbId::State => {
            out.state_idx = -1;
            let ss = j_str(arg, "set");
            if !ss.is_empty() {
                out.cid_hash = fnv1a_64_nz(ss);
            }
            out.state_toggle = has_arg_dict && j_bool(arg, "toggle", false);
        }
        VerbId::Summon => {
            if let Some(v) = arg.get("c").filter(|x| !x.is_null()) {
                out.has_c = true;
                out.c = v.as_f64().unwrap_or(0.0);
            }
            if let Some(v) = arg.get("cd").filter(|x| !x.is_null()) {
                out.has_cd = true;
                out.cd = v.as_f64().unwrap_or(0.0);
            }
            if let Some(v) = arg.get("for").filter(|x| !x.is_null()) {
                out.has_dur = true;
                out.dur = v.as_f64().unwrap_or(0.0);
            }
            let dt_s = arg.get("dtype").and_then(Value::as_str).unwrap_or("phys");
            out.dtype = req_vocab_idx(&k.dt_names, dt_s, "summon unknown dtype")?;
        }
        VerbId::FireArt => {
            let ws = if has_arg_dict {
                arg.get("which").and_then(Value::as_str).unwrap_or("last")
            } else {
                "last"
            };
            out.share = if has_arg_dict {
                j_f64(arg, "share", 1.0)
            } else {
                1.0
            };
            if ws == "longest" {
                out.fire_art_which = FireArtWhich::Longest;
            } else if ws == "last" {
                if let Some(es) = arg
                    .get("filter")
                    .and_then(|f| f.get("element"))
                    .and_then(Value::as_str)
                {
                    out.fire_art_which = FireArtWhich::LastElem;
                    out.el = req_vocab_idx(&k.el_names, es, "fire_art filter unknown element")?;
                } else {
                    out.fire_art_which = FireArtWhich::Last;
                }
            } else {
                out.fire_art_which = FireArtWhich::ById;
                out.cid_hash = fnv1a_64_nz(ws);
            }
        }
        VerbId::Consume => {
            let el_s = arg
                .get("el")
                .and_then(Value::as_str)
                .ok_or_else(|| "consume missing el".to_owned())?;
            out.el = req_vocab_idx(&k.el_names, el_s, "consume unknown el")?;
            out.side_foe = parse_side_foe(arg, "foe", "consume action")?;
            out.kind_is_buff = parse_kind_is_buff(arg, "debuff", "consume action")?;
            out.n = j_f64(arg, "n", f64::from(1_i32 << 30));
            out.per = j_f64(arg, "per", 1.0);
            if !out.per.is_finite() || out.per == 0.0 {
                return Err("consume action per cannot be 0".to_owned());
            }
            if let Some(arr) = arg.get("then").and_then(Value::as_array) {
                for elem in arr {
                    out.then_actions.push(compile_raw_action(k, elem, None)?);
                }
            }
        }
        VerbId::Strip => {
            out.n = if has_arg_dict {
                j_f64(arg, "n", 1.0)
            } else {
                1.0
            };
            out.el = -1;
            if let Some(es) = arg
                .get("el")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                out.el = req_vocab_idx(&k.el_names, es, "strip action unknown element")?;
            }
            out.steal = has_arg_dict && j_bool(arg, "steal", false);
            out.as_status = has_arg_dict && j_bool(arg, "as_status", false);
        }
        VerbId::Refresh => {
            out.side_foe = parse_side_foe(arg, "foe", "refresh action")?;
            out.kind_is_buff = parse_kind_is_buff(arg, "debuff", "refresh action")?;
            out.el = -1;
            if let Some(es) = arg
                .get("el")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                out.el = req_vocab_idx(&k.el_names, es, "refresh action unknown element")?;
            }
            out.hold = has_arg_dict && j_bool(arg, "hold", false);
            if let Some(al) = arg.get("at_least").filter(|x| !x.is_null()) {
                out.has_at_least = true;
                out.at_least = al.as_f64().unwrap_or(0.0);
            }
        }
        VerbId::Protect => {
            let el_s = arg
                .get("el")
                .and_then(Value::as_str)
                .ok_or_else(|| "protect missing el".to_owned())?;
            out.el = req_vocab_idx(&k.el_names, el_s, "protect action unknown element")?;
            if let Some(ff) = arg.get("for_first").filter(|x| !x.is_null()) {
                out.has_for_first = true;
                out.for_first = ff.as_f64().unwrap_or(0.0);
            }
            out.swap_buff = j_bool(arg, "swap_buff", false);
        }
        VerbId::StoreDamage => {
            out.share = if has_arg_dict {
                j_f64(arg, "share", 0.0)
            } else {
                0.0
            };
            if let Some(ev) = arg.get("every").filter(|x| !x.is_null()) {
                out.has_every = true;
                out.every = ev.as_f64().unwrap_or(0.0);
            }
        }
        VerbId::ReturnDamage => {
            out.share = if has_arg_dict {
                j_f64(arg, "share", 0.0)
            } else {
                0.0
            };
            let dt_s = arg.get("dtype").and_then(Value::as_str).unwrap_or("phys");
            out.dtype = req_vocab_idx(&k.dt_names, dt_s, "return_damage unknown dtype")?;
        }
        VerbId::Cull => {
            out.share = arg
                .as_f64()
                .ok_or_else(|| "cull requires numeric threshold".to_owned())?
        }
        VerbId::RefuseDown => out.share = j_f64(arg, "hp_share", 0.0),
        VerbId::LastAct => {
            out.c = j_f64(arg, "c", 0.0);
            let dt_s = arg.get("dtype").and_then(Value::as_str).unwrap_or("phys");
            out.dtype = req_vocab_idx(&k.dt_names, dt_s, "last_act unknown dtype")?;
        }
        VerbId::StopClock => {
            out.side_foe = parse_side_foe(arg, "foe", "stop_clock action")?;
            out.dur = j_f64(arg, "seconds", 0.0);
        }
        VerbId::LastActWindow => {
            let mut ws = LastActWindowSpec {
                seconds: j_f64(arg, "seconds", 0.0),
                every: j_f64(arg, "every", 1.0),
                ..LastActWindowSpec::default()
            };
            if !ws.every.is_finite() || ws.every <= 0.0 || gmath::ms(ws.every) <= 0 {
                return Err("last_act_window every must be > 0".to_owned());
            }
            if let Some(sp_s) = arg
                .get("spend")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                ws.spend_hash = fnv1a_64_nz(sp_s);
                ws.spend_counter_idx = -1;
            }
            if let Some(hits) = arg.get("hits").and_then(Value::as_array) {
                for elem in hits {
                    check_allowed_keys("last_act_window.hits", elem, &["c", "dtype"])?;
                    let dt_s = elem.get("dtype").and_then(Value::as_str).unwrap_or("phys");
                    let dtype = req_vocab_idx(&k.dt_names, dt_s, "last_act_window unknown dtype")?;
                    ws.hits.push(WindowHit {
                        c: j_f64(elem, "c", 0.0),
                        dtype,
                    });
                }
            }
            out.window_spec = Some(Box::new(ws));
        }
        VerbId::BurnPill => {
            out.n = if has_arg_dict {
                j_f64(arg, "stacks_per_grade", 4.0)
            } else {
                4.0
            };
            out.dur = if has_arg_dict {
                j_f64(arg, "for", 6.0)
            } else {
                6.0
            };
            out.belt_pill_mode = match j_str(arg, "belt_effect") {
                "heal_hp_pct" => 1,
                "gain_qi_pct" => 2,
                "cleanse_debuffs" => 3,
                "soul_shield_pct" => 4,
                _ => 0,
            };
            if out.belt_pill_mode > 0 {
                out.belt_pill_val = j_f64(arg, "value", 0.0);
            }
        }
        VerbId::BurnLife => {
            out.share = j_f64(arg, "share", 0.0);
            out.n = j_f64(arg, "years", 0.0);
        }
        VerbId::MoveOwnDebuffs => {
            out.share = j_f64(arg, "pay_per_stack", 0.0);
            out.n = match arg.get("n") {
                Some(v) if v.as_str() == Some("all") || v.is_null() => 0.0,
                Some(v) => v.as_f64().unwrap_or(0.0).max(0.0),
                None => 0.0,
            };
        }
        VerbId::Meter => {
            out.cid_hash = fnv1a_64_nz(j_str(arg, "id"));
            out.meter_idx = -1;
            if let Some(arr) = arg.get("success").and_then(Value::as_array) {
                for e in arr {
                    out.then_actions.push(compile_raw_action(k, e, None)?);
                }
            }
            if let Some(arr) = arg.get("failure").and_then(Value::as_array) {
                for e in arr {
                    out.otherwise_actions.push(compile_raw_action(k, e, None)?);
                }
            }
        }
        VerbId::WardGrow => {
            out.ward_of_hp = arg.get("of").and_then(Value::as_str).unwrap_or("hp") == "hp";
            out.share = j_f64(arg, "share", 0.0);
            out.past_peak = j_bool(arg, "past_peak", false);
        }
        VerbId::ReleaseWard => {
            out.el = -1;
            if let Some(cs) = arg
                .get("consume")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                out.el = req_vocab_idx(&k.el_names, cs, "release_ward unknown consume element")?;
            }
            out.more_per_stack = j_f64(arg, "more_per_stack", 0.0);
            let dt_s = arg.get("dtype").and_then(Value::as_str).unwrap_or("cold");
            out.dtype = req_vocab_idx(&k.dt_names, dt_s, "release_ward unknown dtype")?;
        }
        VerbId::Decoy => {
            out.n = if has_arg_dict {
                j_f64(arg, "n", 1.0)
            } else {
                1.0
            }
        }
        VerbId::GroundTag => {
            let tg = j_str(arg, "tag");
            if tg.is_empty() {
                return Err("ground_tag missing tag".to_owned());
            }
            out.ground_tag_id = k.intern_tag(tg);
            if let Some(fv) = arg.get("for").filter(|x| !x.is_null()) {
                out.has_dur = true;
                out.dur = fv.as_f64().unwrap_or(0.0);
            }
            out.cost_qi_share = j_f64(arg, "cost_qi_share", 0.0);
        }
        VerbId::SwapLoadout => {
            out.min_cd = if has_arg_dict {
                j_f64(arg, "min_cd", 0.0)
            } else {
                0.0
            }
        }
        VerbId::RemoveArt => {
            out.min_cd = j_f64(arg, "min_cd", 6.0);
            out.slot = j_i64(arg, "slot", -1) as i32;
            out.refund_qi_share = j_f64(arg, "refund_qi_share", 0.30);
        }
        VerbId::CopyFoeArt => {
            out.dmg_mult = j_f64(arg, "dmg_mult", 0.7);
            out.half_first_cd = j_bool(arg, "half_first_cd", false);
            out.free_cost_cap = j_f64(arg, "free_cost_cap", 0.0);
            out.lock_one = j_bool(arg, "lock_one", false);
        }
        VerbId::PayHp => {
            out.share = j_f64(arg, "share", 0.0);
            if !out.share.is_finite() || out.share <= 0.0 || out.share > 1.0 {
                return Err(format!(
                    "pay_hp share must be in (0.0, 1.0] (got {})",
                    out.share
                ));
            }
            let of_s = arg.get("of").and_then(Value::as_str).unwrap_or("cur");
            out.of_amount = match of_s {
                "cur" => false,
                "max" => true,
                other => return Err(format!("pay_hp unknown of: {other}")),
            };
        }
    }
    Ok(out)
}
