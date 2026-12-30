//! JSON unpackers for `ActionDef`, `ArtOverrideDef`, and `ArtDef` base fields
//! matching `native/fight_core/src/pack_common.hpp:1461-2680`.

use serde_json::Value;
use sim_core::{OrdMap, gmath};

use super::pack_expr::{
    j_bool, j_f64, j_i64, j_str, unpack_filter_key, unpack_status_spec, val_as_f64_or_bool,
};
pub use super::pack_override::{unpack_art_base, unpack_override, unpack_override_field};
use super::vocab::{
    is_filter_key, is_next_cost_filter_key, is_temp_mod_filter_key, parse_event_id, parse_mod_key,
    parse_verb_id,
};
use super::{index_of_name, index_of_status, parse_kind_is_buff, parse_side_foe, req_vocab_idx};
use crate::types::{
    ActionDef, Constants, EventId, FireArtWhich, LastActWindowSpec, ModKV, ModKeyId, TimerWhich,
    VerbId, WindowHit, fnv1a_64_nz,
};

/// Unpacks an [`ActionDef`] from packed JSON (`pack_common.hpp::unpack_action`).
pub fn unpack_action(
    k: &Constants,
    counter_index: &OrdMap<String, i32>,
    state_index: &OrdMap<String, i32>,
    meter_index: &OrdMap<String, i32>,
    ad: &Value,
) -> Result<ActionDef, String> {
    let verb_s = ad
        .get("verb")
        .and_then(Value::as_str)
        .ok_or_else(|| "action missing verb".to_owned())?;
    let verb =
        parse_verb_id(verb_s).ok_or_else(|| format!("unknown or unported verb: {verb_s}"))?;
    let mut out = ActionDef {
        verb,
        ..ActionDef::default()
    };
    let arg_opt = ad.get("arg").filter(|x| x.is_object());
    let arg = arg_opt.unwrap_or(&Value::Null);
    match verb {
        VerbId::Mod => {
            let obj = arg_opt
                .and_then(Value::as_object)
                .ok_or_else(|| "mod action requires Dictionary arg".to_owned())?;
            for (ks, v) in obj {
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
                        .ok_or_else(|| format!("unknown or unported mod key: {ks}"))?;
                    let mv = val_as_f64_or_bool(v);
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
                    out.mod_entries.push(ModKV { key: mk, val: mv });
                }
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
                    return Err(format!("free_hit unknown dtype: {dt_s}"));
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
                .ok_or_else(|| "stacks action missing el".to_owned())?;
            let el = index_of_name(&k.el_names, el_s);
            if el < 0 {
                return Err(format!("stacks action unknown element: {el_s}"));
            }
            out.el = el;
            out.n = j_f64(arg, "n", 0.0);
            if let Some(fv) = arg.get("for").filter(|x| !x.is_null()) {
                out.has_dur = true;
                out.dur = fv.as_f64().unwrap_or(0.0);
            }
            out.side_foe = match arg.get("side").and_then(Value::as_str).unwrap_or("foe") {
                "foe" => true,
                "own" => false,
                other => return Err(format!("stacks action unknown side: {other}")),
            };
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
                    _ => return Err(format!("stacks action unknown kind: {ks}")),
                }
            }
            if let Some(ms) = arg.get("mark").and_then(Value::as_str) {
                out.mark_tag = k.intern_tag(ms);
            }
            out.is_companion = j_bool(arg, "is_companion", false);
        }
        VerbId::Status => {
            if arg_opt.is_none() {
                return Err("status spec missing id".to_owned());
            }
            out.status_spec = Some(Box::new(unpack_status_spec(k, arg, true)?));
            out.side_foe = match arg.get("side").and_then(Value::as_str).unwrap_or("foe") {
                "foe" => true,
                "own" => false,
                other => return Err(format!("status action unknown side: {other}")),
            };
        }
        VerbId::Cleanse => {
            if let Some(ss) = arg
                .get("status")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                let sid = index_of_status(k, ss);
                if sid < 0 {
                    return Err(format!("cleanse action unknown status: {ss}"));
                }
                out.cleanse_sid = sid;
            }
            out.cleanse_curses = j_f64(arg, "curses", 0.0);
            out.n = j_f64(arg, "n", 1.0);
            out.el = -1;
            if let Some(es) = arg
                .get("el")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                let el = index_of_name(&k.el_names, es);
                if el < 0 {
                    return Err(format!("cleanse action unknown element: {es}"));
                }
                out.el = el;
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
            out.dtype = index_of_name(&k.dt_names, dt_s);
            if out.dtype < 0 {
                return Err(format!("self_hit unknown dtype: {dt_s}"));
            }
        }
        VerbId::Emit => {
            let ev_s = arg
                .get("event")
                .and_then(Value::as_str)
                .ok_or_else(|| "emit action missing event".to_owned())?;
            let ev_id = parse_event_id(ev_s)
                .filter(|&e| e != EventId::Always)
                .ok_or_else(|| format!("emit unknown event: {ev_s}"))?;
            out.emit_event = ev_id;
        }
        VerbId::Counter => {
            out.side_foe = match arg.get("side").and_then(Value::as_str).unwrap_or("own") {
                "own" => false,
                "foe" => true,
                other => return Err(format!("counter unknown side: {other}")),
            };
            let tag_s = j_str(arg, "tag");
            if tag_s == "growing" {
                out.by_growing = true;
                out.own_counter_idx = -1;
            } else {
                let cid = arg
                    .get("id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "counter action missing id".to_owned())?;
                out.cid_hash = fnv1a_64_nz(cid);
                out.own_counter_idx = if !out.side_foe {
                    *counter_index
                        .get(cid)
                        .ok_or_else(|| format!("undefined own counter: {cid}"))?
                } else {
                    -1
                };
            }
            out.add_val = j_f64(arg, "add", 1.0);
            if let Some(sv) = arg.get("set").filter(|x| !x.is_null()) {
                out.has_set = true;
                out.set_val = sv.as_f64().unwrap_or(0.0);
            }
        }
        VerbId::Bank => {}
        VerbId::SwapLoadout => {
            out.min_cd = j_f64(arg, "min_cd", 0.0);
        }
        VerbId::Timer => {
            out.side_foe = parse_side_foe(arg, "own", "timer action")?;
            out.by = j_f64(arg, "by", 0.0);
            out.timer_which = match arg.get("which").and_then(Value::as_str).unwrap_or("all") {
                "all" => TimerWhich::All,
                "others" => TimerWhich::Others,
                "longest" => TimerWhich::Longest,
                "next" => TimerWhich::Next,
                other => return Err(format!("timer unknown which: {other}")),
            };
        }
        VerbId::State => {
            out.state_idx = -1;
            if let Some(ss) = arg
                .get("set")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                out.state_idx = *state_index
                    .get(ss)
                    .ok_or_else(|| format!("undefined state: {ss}"))?;
            }
            out.state_toggle = j_bool(arg, "toggle", false);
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
            out.dtype = index_of_name(&k.dt_names, dt_s);
            if out.dtype < 0 {
                return Err(format!("summon unknown dtype: {dt_s}"));
            }
        }
        VerbId::FireArt => {
            let which_s = arg.get("which").and_then(Value::as_str).unwrap_or("last");
            out.share = j_f64(arg, "share", 1.0);
            if which_s == "longest" {
                out.fire_art_which = FireArtWhich::Longest;
            } else if which_s == "last" {
                if let Some(es) = arg
                    .get("filter")
                    .and_then(|f| f.get("element"))
                    .and_then(Value::as_str)
                {
                    let el = index_of_name(&k.el_names, es);
                    if el < 0 {
                        return Err(format!("fire_art unknown element: {es}"));
                    }
                    out.fire_art_which = FireArtWhich::LastElem;
                    out.el = el;
                } else {
                    out.fire_art_which = FireArtWhich::Last;
                }
            } else {
                out.fire_art_which = FireArtWhich::ById;
                out.cid_hash = fnv1a_64_nz(which_s);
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
            if let Some(arr) = ad.get("then").and_then(Value::as_array) {
                for elem in arr {
                    out.then_actions.push(unpack_action(
                        k,
                        counter_index,
                        state_index,
                        meter_index,
                        elem,
                    )?);
                }
            }
        }
        VerbId::Strip => {
            out.n = j_f64(arg, "n", 1.0);
            out.el = -1;
            if let Some(es) = arg
                .get("el")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                out.el = req_vocab_idx(&k.el_names, es, "strip action unknown element")?;
            }
            out.steal = j_bool(arg, "steal", false);
            out.as_status = j_bool(arg, "as_status", false);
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
            out.hold = j_bool(arg, "hold", false);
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
            out.share = j_f64(arg, "share", 0.0);
            if let Some(ev) = arg.get("every").filter(|x| !x.is_null()) {
                out.has_every = true;
                out.every = ev.as_f64().unwrap_or(0.0);
            }
        }
        VerbId::ReturnDamage => {
            out.share = j_f64(arg, "share", 0.0);
            let dt_s = arg.get("dtype").and_then(Value::as_str).unwrap_or("phys");
            out.dtype = req_vocab_idx(&k.dt_names, dt_s, "return_damage unknown dtype")?;
        }
        VerbId::Cull => {
            out.share = ad
                .get("arg")
                .and_then(Value::as_f64)
                .ok_or_else(|| "cull requires numeric arg".to_owned())?;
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
                ws.spend_counter_idx = counter_index.get(sp_s).copied().unwrap_or(-1);
            }
            if let Some(hits) = arg.get("hits").and_then(Value::as_array) {
                for elem in hits {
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
            out.n = j_f64(arg, "stacks_per_grade", 4.0);
            out.dur = j_f64(arg, "for", 6.0);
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
            let mid = j_str(arg, "id");
            out.cid_hash = fnv1a_64_nz(mid);
            out.meter_idx = meter_index.get(mid).copied().unwrap_or(-1);
            if let Some(arr) = ad.get("then").and_then(Value::as_array) {
                for elem in arr {
                    out.then_actions.push(unpack_action(
                        k,
                        counter_index,
                        state_index,
                        meter_index,
                        elem,
                    )?);
                }
            }
            if let Some(arr) = ad.get("otherwise").and_then(Value::as_array) {
                for elem in arr {
                    out.otherwise_actions.push(unpack_action(
                        k,
                        counter_index,
                        state_index,
                        meter_index,
                        elem,
                    )?);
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
        VerbId::Decoy => out.n = j_f64(arg, "n", 1.0),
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
