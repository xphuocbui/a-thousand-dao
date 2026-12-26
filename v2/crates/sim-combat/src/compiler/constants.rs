//! Runtime combat [`Constants`] constructors from `GameData` (`combat_constants.gd`)
//! and from packed JSON (`pack_common.hpp::unpack_constants`).

use serde_json::{Map, Value};
use sim_core::gmath;
use sim_data::{DataVal, GameData};

use super::index_of_name;
use super::pack_expr::{j_bool, j_f64, j_i64, j_str, j_strings, val_as_f64_or_bool};
use super::vocab::{parse_buff_key, parse_debuff_key, parse_mod_key};
use crate::types::{
    Constants, MAX_LAYERS, MAXDT, MAXEL, MAXST, ModKV, PrepChoiceSpec, StatusDef, TAG_NONE,
    fnv1a_64_nz,
};

/// Canonical engine damage type table matching `CombatConstants.DTYPES`.
pub const DTYPES: [&str; 9] = [
    "phys",
    "elem",
    "fire",
    "cold",
    "lightning",
    "force",
    "chaos",
    "soul",
    "light",
];

/// Canonical engine element table matching `CombatConstants.ELEMENTS`.
pub const ELEMENTS: [&str; 11] = [
    "", "fire", "water", "earth", "metal", "wood", "ice", "thunder", "wind", "light", "dark",
];

/// Converts a compact [`DataVal`] into [`serde_json::Value`].
#[must_use]
pub fn data_val_to_json(dv: &DataVal) -> Value {
    match dv {
        DataVal::Null => Value::Null,
        DataVal::Bool(b) => Value::Bool(*b),
        DataVal::Int(i) => Value::Number((*i).into()),
        DataVal::Float(f) => serde_json::Number::from_f64(*f).map_or(Value::Null, Value::Number),
        DataVal::Str(s) => Value::String(s.clone()),
        DataVal::List(items) => Value::Array(items.iter().map(data_val_to_json).collect()),
        DataVal::Map(m) => {
            let mut obj = Map::with_capacity(m.len());
            for (k, v) in m.iter() {
                obj.insert(k.clone(), data_val_to_json(v));
            }
            Value::Object(obj)
        }
    }
}

/// Builds [`Constants`] directly from loaded [`GameData`] (`combat_engine.json` + `realms`).
pub fn constants_from_game_data(gd: &GameData) -> Result<Constants, String> {
    let ce = &gd.combat_engine;
    let mut d = Map::new();
    for (k, v) in ce.k.iter() {
        d.insert(k.clone(), data_val_to_json(v));
    }
    let map_f64 = |key: &str, default: f64| -> f64 {
        d.get(key)
            .and_then(|x| x.as_f64().or_else(|| x.as_i64().map(|i| i as f64)))
            .unwrap_or(default)
    };
    let pulse = map_f64("pulse", 0.5);
    let time_limit = map_f64("time_limit", 60.0);
    let fatigue_start = map_f64("fatigue_start", 30.0);
    let cooldown_min = map_f64("cooldown_min", 0.5);
    let recharge_delay = map_f64("recharge_delay", 2.0);
    let soul_lockout = map_f64("soul_lockout", 10.0);
    let escape_channel = map_f64("escape_channel", 2.0);
    d.insert("pulse_ms".to_owned(), Value::from(gmath::ms(pulse)));
    d.insert(
        "time_limit_ms".to_owned(),
        Value::from(gmath::ms(time_limit)),
    );
    d.insert(
        "fatigue_start_ms".to_owned(),
        Value::from(gmath::ms(fatigue_start)),
    );
    d.insert(
        "cooldown_min_ms".to_owned(),
        Value::from(gmath::ms(cooldown_min)),
    );
    d.insert(
        "recharge_delay_ms".to_owned(),
        Value::from(gmath::ms(recharge_delay)),
    );
    d.insert(
        "soul_lockout_ms".to_owned(),
        Value::from(gmath::ms(soul_lockout)),
    );
    d.insert(
        "escape_channel_ms".to_owned(),
        Value::from(gmath::ms(escape_channel)),
    );
    d.insert(
        "u".to_owned(),
        Value::Array(ce.u.iter().copied().map(Value::from).collect()),
    );
    d.insert(
        "supp".to_owned(),
        Value::Array(ce.supp.iter().copied().map(Value::from).collect()),
    );
    d.insert(
        "block_unit".to_owned(),
        Value::Array(ce.block_unit.iter().copied().map(Value::from).collect()),
    );
    d.insert(
        "realm_lifespan".to_owned(),
        Value::Array(
            gd.realms
                .iter()
                .map(|(_, _, r)| Value::from(f64::from(r.lifespan)))
                .collect(),
        ),
    );
    d.insert(
        "dtypes".to_owned(),
        Value::Array(DTYPES.iter().map(|s| Value::from(*s)).collect()),
    );
    d.insert(
        "elements".to_owned(),
        Value::Array(ELEMENTS.iter().map(|s| Value::from(*s)).collect()),
    );
    d.insert(
        "request_tags".to_owned(),
        Value::Array(ce.request_tags.iter().cloned().map(Value::from).collect()),
    );

    let mut buff_m = Map::new();
    for (el, tab) in ce.buff.iter() {
        let mut inner = Map::new();
        for (stat, val) in tab.iter() {
            inner.insert(stat.clone(), Value::from(*val));
        }
        buff_m.insert(el.clone(), Value::Object(inner));
    }
    d.insert("buff".to_owned(), Value::Object(buff_m));

    let mut debuff_m = Map::new();
    for (el, tab) in ce.debuff.iter() {
        let mut inner = Map::new();
        for (stat, val) in tab.iter() {
            inner.insert(stat.clone(), Value::from(*val));
        }
        debuff_m.insert(el.clone(), Value::Object(inner));
    }
    d.insert("debuff".to_owned(), Value::Object(debuff_m));

    let mut tt_m = Map::new();
    for (el, dt) in ce.tick_type.iter() {
        tt_m.insert(el.clone(), Value::from(dt.as_str()));
    }
    d.insert("tick_type".to_owned(), Value::Object(tt_m));

    let mut et_m = Map::new();
    for (el, dt) in ce.elem_type.iter() {
        et_m.insert(el.clone(), Value::from(dt.as_str()));
    }
    d.insert("elem_type".to_owned(), Value::Object(et_m));

    let mut st_m = Map::new();
    for (sid, sdef) in ce.status.iter() {
        let mut inner = Map::new();
        for (fk, fv) in sdef.fields.iter() {
            inner.insert(fk.clone(), data_val_to_json(fv));
        }
        inner
            .entry("kind".to_owned())
            .or_insert_with(|| Value::from(sdef.kind.as_str()));
        if !sdef.dtype.is_empty() {
            inner
                .entry("dtype".to_owned())
                .or_insert_with(|| Value::from(sdef.dtype.as_str()));
        }
        inner
            .entry("c_tick".to_owned())
            .or_insert_with(|| Value::from(sdef.c_tick));
        st_m.insert(sid.clone(), Value::Object(inner));
    }
    d.insert("status".to_owned(), Value::Object(st_m));

    let mut pc_m = Map::new();
    for (pid, pdef) in ce.prep_choices.iter() {
        let mut inner = Map::new();
        for (fk, fv) in pdef.fields.iter() {
            inner.insert(fk.clone(), data_val_to_json(fv));
        }
        pc_m.insert(pid.clone(), Value::Object(inner));
    }
    d.insert("prep_choices".to_owned(), Value::Object(pc_m));

    unpack_constants_json(&Value::Object(d))
}

/// Unpacks [`Constants`] from a packed constants JSON object (`pack_common.hpp::unpack_constants`).
pub fn unpack_constants_json(d: &Value) -> Result<Constants, String> {
    let mut k = Constants {
        fatigue_start: j_f64(d, "fatigue_start", 0.0),
        fatigue_units: j_f64(d, "fatigue_units", 0.0),
        fatigue_pow: j_f64(d, "fatigue_pow", 0.0),
        time_limit: j_f64(d, "time_limit", 0.0),
        fatigue_by_realm: j_bool(d, "fatigue_by_realm", false),
        health_mult: j_f64(d, "health_mult", 1.0),
        regen_base: j_f64(d, "regen_base", 0.0),
        regen_k: j_f64(d, "regen_k", 0.0),
        cost_scale: j_f64(d, "cost_scale", 1.0),
        drain_scale: j_f64(d, "drain_scale", 1.0),
        cooldown_min: j_f64(d, "cooldown_min", 0.5),
        basic_cooldown: j_f64(d, "basic_cooldown", 1.0),
        pulse: j_f64(d, "pulse", 0.5),
        bypass_cap: j_f64(d, "bypass_cap", 0.0),
        pierce_cap: j_f64(d, "pierce_cap", 0.0),
        health_units: j_f64(d, "health_units", 0.0),
        qi_units: j_f64(d, "qi_units", 0.0),
        cost_red_cap: j_f64(d, "cost_red_cap", 0.0),
        reserve_cap: j_f64(d, "reserve_cap", 0.0),
        pay_keep_health: j_f64(d, "pay_keep_health", 0.0),
        min_hit: j_f64(d, "min_hit", 0.0),
        crit_cap: j_f64(d, "crit_cap", 0.0),
        evade_cap: j_f64(d, "evade_cap", 0.0),
        recharge_delay: j_f64(d, "recharge_delay", 0.0),
        shield_recharge: j_f64(d, "shield_recharge", 0.0),
        min_batch: j_f64(d, "min_batch", 0.0),
        curse_duration_max: j_f64(d, "curse_duration_max", 0.0),
        slowed_time_pct: j_f64(d, "slowed_time_pct", 0.0),
        status_chance_min: j_f64(d, "status_chance_min", 0.0),
        status_chance_max: j_f64(d, "status_chance_max", 1.0),
        cleanse_min_stacks: j_f64(d, "cleanse_min_stacks", 0.0),
        soul_beta: j_f64(d, "soul_beta", 0.0),
        rho_min: j_f64(d, "rho_min", 0.0),
        soul_cap: j_f64(d, "soul_cap", 0.0),
        curse_heal_taken_max: j_f64(d, "curse_heal_taken_max", 0.0),
        curse_cost_raise_max: j_f64(d, "curse_cost_raise_max", 0.5),
        curse_drain_raise_max: j_f64(d, "curse_drain_raise_max", 0.5),
        broken_threshold: j_f64(d, "broken_threshold", 0.0),
        escape_realm_step: j_f64(d, "escape_realm_step", 0.0),
        escape_lock_penalty: j_f64(d, "escape_lock_penalty", 0.0),
        escape_min: j_f64(d, "escape_min", 0.0),
        escape_max: j_f64(d, "escape_max", 0.0),
        stops_cap_chaos: j_f64(d, "stops_cap_chaos", 0.5),
        stops_cap_soul: j_f64(d, "stops_cap_soul", 0.3),
        sundered_res_pts: j_f64(d, "sundered_res_pts", 0.0),
        exposed_res_all: j_f64(d, "exposed_res_all", 0.0),
        leaking_bill_up: j_f64(d, "leaking_bill_up", 0.0),
        heavy_cost_up: j_f64(d, "heavy_cost_up", 0.0),
        stagnation_dampen: j_f64(d, "stagnation_dampen", 0.0),
        withering_heal_taken: j_f64(d, "withering_heal_taken", 0.0),
        slackened_soul_res: j_f64(d, "slackened_soul_res", 0.0),
        curse_slots: j_i64(d, "curse_slots", 0) as i32,
        slowed_cap: j_i64(d, "slowed_cap", 0) as i32,
        trig_cap: j_i64(d, "trig_cap", 0) as i32,
        trig_depth: j_i64(d, "trig_depth", 0) as i32,
        avoid_budget: j_i64(d, "avoid_budget", 2) as i32,
        trig_budget: j_f64(d, "trig_budget", 0.0),
        trig_floor_u: j_f64(d, "trig_floor_u", 0.0),
        fire_log_ms: j_i64(d, "fire_log_ms", 30_000),
        pulse_ms: j_i64(d, "pulse_ms", 0),
        time_limit_ms: j_i64(d, "time_limit_ms", 0),
        fatigue_start_ms: j_i64(d, "fatigue_start_ms", 0),
        cooldown_min_ms: j_i64(d, "cooldown_min_ms", 0),
        recharge_delay_ms: j_i64(d, "recharge_delay_ms", 0),
        soul_lockout_ms: j_i64(d, "soul_lockout_ms", 0),
        escape_channel_ms: j_i64(d, "escape_channel_ms", 0),
        delay_window_ms: opt_ms(d, "delay_window_ms", "delay_window", 3000),
        fight_hour_ms: opt_ms(d, "fight_hour_ms", "fight_hour", 15_000),
        lost_last_keep_ms: opt_ms(d, "lost_last_keep_ms", "lost_last_keep", 10_000),
        composed_after_ms: opt_ms(d, "composed_after_ms", "composed_after", 3000),
        pressing_after_ms: opt_ms(d, "pressing_after_ms", "pressing_after", 3000),
        act_window_ms: opt_ms(d, "act_window_ms", "act_window", 3000),
        delay_falloff: j_f64(d, "delay_falloff", 0.5),
        summon_c: j_f64(d, "summon_c", 0.5),
        summon_for: j_f64(d, "summon_for", 10.0),
        injury_every: j_f64(d, "injury_every", 3.0),
        refuse_down_health: j_f64(d, "refuse_down_health", 1.0),
        purity_stack_power: j_f64(d, "purity_stack_power", 0.002),
        water_ice_share: j_f64(d, "water_ice_share", 0.5),
        c_comp_cap: j_f64(d, "c_comp_cap", 1.0),
        ..Constants::default()
    };
    if k.pulse_ms <= 0 {
        return Err("pulse_ms must be > 0".to_owned());
    }
    if !k.cooldown_min.is_finite() || k.cooldown_min <= 0.0 {
        return Err("cooldown_min must be finite and > 0".to_owned());
    }
    if !k.regen_k.is_finite() || k.regen_k <= 0.0 {
        return Err("regen_k must be finite and > 0".to_owned());
    }
    if !k.cost_scale.is_finite() || k.cost_scale <= 0.0 {
        return Err("cost_scale must be finite and > 0".to_owned());
    }
    k.u = read_f64_vec(d, "u");
    if k.u.is_empty() || k.u.iter().any(|&v| !v.is_finite() || v <= 0.0) {
        return Err("bad u (must have >= 1 finite positive realm entry)".to_owned());
    }
    k.realm_def = read_f64_vec(d, "realm_def");
    k.supp = read_f64_vec(d, "supp");
    k.block_unit = read_f64_vec(d, "block_unit");
    if k.realm_def.len() != k.u.len()
        || k.supp.len() != k.u.len()
        || k.block_unit.len() != k.u.len()
    {
        return Err("realm curves (u, realm_def, supp, block_unit) length mismatch".to_owned());
    }
    if k.realm_def.iter().any(|&v| !v.is_finite() || v <= 0.0) {
        return Err("realm_def entries must be finite and > 0".to_owned());
    }
    k.realm_lifespan = read_f64_vec(d, "realm_lifespan");
    if let Some(arr) = d.get("layer_caps").and_then(Value::as_array) {
        for i in 0..MAX_LAYERS.min(arr.len()) {
            k.layer_caps[i] = arr[i].as_f64().unwrap_or(0.0);
        }
    }
    if let Some(arr) = d.get("l1_soft").and_then(Value::as_array) {
        if let Some(v) = arr.first().and_then(Value::as_f64) {
            k.l1_soft[0] = v;
        }
        if let Some(v) = arr.get(1).and_then(Value::as_f64) {
            k.l1_soft[1] = v;
        }
    }
    let bl3 = read_f64_vec(d, "body_as_l3_pts");
    if !bl3.is_empty() {
        k.body_as_l3_pts = bl3;
    }
    let cgs = read_f64_vec(d, "carried_ground_shares");
    if cgs.len() == 3 {
        k.carried_ground_shares = [cgs[0], cgs[1], cgs[2]];
    }

    if let Some(pc_v) = d
        .get("prep_choices")
        .or_else(|| d.get("PREP_CHOICES"))
        .filter(|x| x.is_object())
    {
        unpack_prep_choices_map(pc_v, &mut k.prep_choices)?;
    }

    k.dt_names = j_strings(d.get("dtypes").ok_or_else(|| "missing dtypes".to_owned())?)?;
    k.el_names = j_strings(
        d.get("elements")
            .ok_or_else(|| "missing elements".to_owned())?,
    )?;
    if k.dt_names.len() > MAXDT || k.el_names.len() > MAXEL {
        return Err("vocabulary too large".to_owned());
    }
    k.ndt = k.dt_names.len();
    k.nel = k.el_names.len();
    k.dt_phys = index_of_name(&k.dt_names, "phys");
    k.dt_elem = index_of_name(&k.dt_names, "elem");
    k.dt_fire = index_of_name(&k.dt_names, "fire");
    k.dt_cold = index_of_name(&k.dt_names, "cold");
    k.dt_lightning = index_of_name(&k.dt_names, "lightning");
    k.dt_force = index_of_name(&k.dt_names, "force");
    k.dt_chaos = index_of_name(&k.dt_names, "chaos");
    k.dt_soul = index_of_name(&k.dt_names, "soul");
    k.dt_light = index_of_name(&k.dt_names, "light");
    k.el_fire = index_of_name(&k.el_names, "fire");
    k.el_water = index_of_name(&k.el_names, "water");
    k.el_earth = index_of_name(&k.el_names, "earth");
    k.el_metal = index_of_name(&k.el_names, "metal");
    k.el_wood = index_of_name(&k.el_names, "wood");
    k.el_ice = index_of_name(&k.el_names, "ice");
    k.el_thunder = index_of_name(&k.el_names, "thunder");
    k.el_wind = index_of_name(&k.el_names, "wind");
    k.el_light = index_of_name(&k.el_names, "light");
    k.el_dark = index_of_name(&k.el_names, "dark");
    if k.dt_phys < 0 || k.dt_elem < 0 || k.dt_chaos < 0 || k.dt_soul < 0 {
        return Err("dtypes lacks phys, elem, chaos or soul".to_owned());
    }

    for key in ["tags", "request_tags"] {
        if let Some(arr) = d.get(key).and_then(Value::as_array) {
            for ev in arr {
                if let Some(ts) = ev.as_str().filter(|s| !s.is_empty())
                    && !k.tag_index.contains_key(ts)
                {
                    let id = k.tag_names.len() as i32;
                    k.tag_names.push(ts.to_owned());
                    k.tag_index.insert(ts.to_owned(), id);
                }
            }
        }
    }
    k.refresh_cached_tags();

    if let Some(buff) = d.get("buff").and_then(Value::as_object) {
        for (el_name, tab) in buff {
            let e = index_of_name(&k.el_names, el_name);
            if e < 0 {
                return Err(format!("BUFF unknown element: {el_name}"));
            }
            if let Some(tobj) = tab.as_object() {
                for (stat, sv) in tobj {
                    let bk =
                        parse_buff_key(stat).ok_or_else(|| format!("BUFF unknown stat: {stat}"))?;
                    k.buff_tab[e as usize][bk as usize] = sv.as_f64().unwrap_or(0.0);
                }
            }
        }
    }
    if let Some(debuff) = d.get("debuff").and_then(Value::as_object) {
        for (el_name, tab) in debuff {
            let e = index_of_name(&k.el_names, el_name);
            if e < 0 {
                return Err(format!("DEBUFF unknown element: {el_name}"));
            }
            let mut burn = 0.0;
            let mut poison = 0.0;
            if let Some(tobj) = tab.as_object() {
                for (stat, sv) in tobj {
                    let v = sv.as_f64().unwrap_or(0.0);
                    if stat == "burn" {
                        burn = v;
                    } else if stat == "poison" {
                        poison = v;
                    } else {
                        let dk = parse_debuff_key(stat)
                            .ok_or_else(|| format!("DEBUFF unknown stat: {stat}"))?;
                        k.debuff_tab[e as usize][dk as usize] = v;
                    }
                }
            }
            k.tick_c[e as usize] = burn + poison;
        }
    }
    if let Some(tt) = d.get("tick_type").and_then(Value::as_object) {
        for (el_name, dt_v) in tt {
            let e = index_of_name(&k.el_names, el_name);
            let dt = index_of_name(&k.dt_names, dt_v.as_str().unwrap_or(""));
            if e < 0 || dt < 0 {
                return Err("TICK_TYPE names an unknown element or type".to_owned());
            }
            k.tick_dt[e as usize] = dt;
        }
    }
    if let Some(et) = d.get("elem_type").and_then(Value::as_object) {
        for (el_name, dt_v) in et {
            let e = index_of_name(&k.el_names, el_name);
            let dt = index_of_name(&k.dt_names, dt_v.as_str().unwrap_or(""));
            if e < 0 || dt < 0 {
                return Err("ELEM_TYPE names an unknown element or type".to_owned());
            }
            k.elem_dt[e as usize] = dt;
        }
    }
    for e in 0..k.nel {
        if k.tick_c[e] != 0.0 && k.tick_dt[e] < 0 {
            return Err("an element ticks but has no TICK_TYPE".to_owned());
        }
    }
    if let Some(status) = d.get("status").and_then(Value::as_object) {
        if status.len() + 1 > MAXST {
            return Err("too many statuses".to_owned());
        }
        for (sname, sd) in status {
            let kind = sd
                .get("kind")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .ok_or_else(|| format!("status {sname} missing kind"))?;
            if !matches!(kind, "tick" | "curse" | "buff") {
                return Err(format!("status {sname} has unknown kind: {kind}"));
            }
            let mut s = StatusDef {
                name: sname.clone(),
                name_hash: fnv1a_64_nz(sname),
                tag_id: k.intern_tag(sname),
                is_tick: kind == "tick",
                is_curse: kind == "curse",
                is_buff: kind == "buff",
                dtype: -1,
                c_tick: j_f64(sd, "c_tick", 0.0),
                has_dur: sd.get("dur").is_some_and(|v| !v.is_null()),
                dur: j_f64(sd, "dur", 0.0),
                has_cap: sd.get("cap").is_some_and(|v| !v.is_null()),
                cap: j_f64(sd, "cap", 0.0),
                on_qi: j_bool(sd, "on_qi", false),
                qi_pct: j_f64(sd, "qi_pct", 0.0),
                has_standing: sd.get("standing").is_some_and(|v| !v.is_null()),
                standing: j_f64(sd, "standing", 0.0),
                stacking_none: j_str(sd, "stacking") == "none",
                has_lockout: sd.get("lockout").is_some_and(|v| !v.is_null()),
                lockout: j_f64(sd, "lockout", 0.0),
                stack_timers: j_bool(sd, "stack_timers", false),
                clock_stop: j_bool(sd, "clock_stop", false),
                falloff: j_bool(sd, "falloff", false),
                timer_resisted: j_bool(sd, "timer_resisted", false),
                holds_caster: j_bool(sd, "holds_caster", false),
                off_guard: j_bool(sd, "off_guard", false),
                no_flee: j_bool(sd, "no_flee", false),
                ignore_block: j_bool(sd, "ignore_block", false),
                ends_on_own_hit: j_bool(sd, "ends_on_own_hit", false),
                res_pts: j_f64(sd, "res_pts", 0.0),
                res_all: j_f64(sd, "res_all", 0.0),
                slow_per_stack: j_f64(
                    sd,
                    "slow",
                    if sname == "drunk" {
                        j_f64(d, "drunk_slow", 0.08)
                    } else {
                        0.0
                    },
                ),
                art_speed_down: j_f64(sd, "art_speed_down", 0.0),
                acc_down: j_f64(
                    sd,
                    "acc_down",
                    if sname == "drunk" {
                        j_f64(d, "drunk_acc_down", 0.1)
                    } else {
                        0.0
                    },
                ),
                foe_acc_down: j_f64(sd, "foe_acc_down", 0.0),
                evade_down: j_f64(sd, "evade_down", 0.0),
                crit_down: j_f64(sd, "crit_down", 0.0),
                ward_shield_stop_down: j_f64(sd, "ward_shield_stop_down", 0.0),
                qi_spend_cap_pulse: j_f64(sd, "qi_spend_cap_pulse", 0.0),
                hesitate_every: j_i64(sd, "hesitate_every", 0) as i32,
                hesitate_delay: j_f64(sd, "hesitate_delay", 0.0),
                self_echo_share: j_f64(sd, "self_echo_share", 0.0),
                water_taken_at: j_f64(
                    sd,
                    "water_taken_at",
                    if sname == "drunk" {
                        j_f64(d, "drunk_water_taken_at", 3.0)
                    } else {
                        0.0
                    },
                ),
                water_taken: j_f64(
                    sd,
                    "water_taken",
                    if sname == "drunk" {
                        j_f64(d, "drunk_water_taken", 0.1)
                    } else {
                        0.0
                    },
                ),
                wake_cut: j_f64(
                    sd,
                    "wake_cut",
                    if sname == "sleep" {
                        j_f64(d, "sleep_wake_cut", 0.2)
                    } else {
                        0.0
                    },
                ),
                ..StatusDef::default()
            };
            if let Some(tv) = sd.get("tags").and_then(Value::as_array) {
                for ev in tv {
                    if let Some(ts) = ev.as_str() {
                        let tid = k.intern_tag(ts);
                        if tid != TAG_NONE {
                            s.extra_tags.push(tid);
                        }
                    }
                }
            }
            if let Some(ts) = sd.get("tag").and_then(Value::as_str) {
                let tid = k.intern_tag(ts);
                if tid != TAG_NONE {
                    s.extra_tags.push(tid);
                }
            }
            if let Some(dv) = sd.get("dtype").filter(|v| !v.is_null()) {
                let ds = dv
                    .as_str()
                    .ok_or_else(|| format!("status {sname} dtype must be string"))?;
                let dt = index_of_name(&k.dt_names, ds);
                if dt < 0 {
                    return Err(format!("status {sname} has an unknown dtype: {ds}"));
                }
                s.dtype = dt;
            }
            k.status.push(s);
        }
    }
    let ii_idx = super::index_of_status(&k, "internal_injury");
    k.sid_internal_injury = if ii_idx >= 0 {
        ii_idx
    } else {
        let idx = k.status.len() as i32;
        k.status.push(StatusDef {
            name: "internal_injury".to_owned(),
            name_hash: fnv1a_64_nz("internal_injury"),
            tag_id: k.intern_tag("internal_injury"),
            dtype: -1,
            ..StatusDef::default()
        });
        idx
    };
    k.sid_sundered = super::index_of_status(&k, "sundered");
    k.sid_exposed = super::index_of_status(&k, "exposed");
    k.sid_leaking = super::index_of_status(&k, "leaking_ward");
    k.sid_heavy = super::index_of_status(&k, "heavy_breath");
    k.sid_stagnation = super::index_of_status(&k, "stagnation");
    k.sid_withering = super::index_of_status(&k, "withering");
    k.sid_slackened = super::index_of_status(&k, "slackened_soul");
    k.sid_slowed = super::index_of_status(&k, "slowed_time");
    k.sid_silence = super::index_of_status(&k, "silence");
    k.sid_sealed = super::index_of_status(&k, "sealed_meridian");
    k.sid_off_guard = super::index_of_status(&k, "off_guard");
    k.sid_bound = super::index_of_status(&k, "bound");
    k.sid_sleep = super::index_of_status(&k, "sleep");
    k.sid_charmed = super::index_of_status(&k, "charmed");
    k.sid_drunk = super::index_of_status(&k, "drunk");
    if k.sid_sundered < 0
        || k.sid_exposed < 0
        || k.sid_leaking < 0
        || k.sid_heavy < 0
        || k.sid_stagnation < 0
        || k.sid_withering < 0
        || k.sid_slackened < 0
        || k.sid_slowed < 0
        || k.sid_silence < 0
        || k.sid_sealed < 0
        || k.sid_off_guard < 0
        || k.sid_bound < 0
    {
        return Err("the status catalogue lacks a status the engine reads".to_owned());
    }

    // Copy status scalar caches if not already present on top-level packed JSON
    if k.sundered_res_pts == 0.0 && k.sid_sundered >= 0 {
        k.sundered_res_pts = k.status[k.sid_sundered as usize].res_pts;
    }
    if k.exposed_res_all == 0.0 && k.sid_exposed >= 0 {
        k.exposed_res_all = k.status[k.sid_exposed as usize].res_all;
    }
    if k.slowed_cap == 0 && k.sid_slowed >= 0 {
        k.slowed_cap = k.status[k.sid_slowed as usize].cap as i32;
    }
    if let Some(st_obj) = d.get("status").and_then(Value::as_object) {
        if k.leaking_bill_up == 0.0
            && let Some(lw) = st_obj.get("leaking_ward")
        {
            k.leaking_bill_up = j_f64(lw, "bill_up", 0.0);
        }
        if k.heavy_cost_up == 0.0
            && let Some(hb) = st_obj.get("heavy_breath")
        {
            k.heavy_cost_up = j_f64(hb, "cost_up", 0.0);
        }
        if k.stagnation_dampen == 0.0
            && let Some(sg) = st_obj.get("stagnation")
        {
            k.stagnation_dampen = j_f64(sg, "regen_dampen", 0.0);
        }
        if k.withering_heal_taken == 0.0
            && let Some(wt) = st_obj.get("withering")
        {
            k.withering_heal_taken = j_f64(wt, "heal_taken", 0.0);
        }
        if k.slackened_soul_res == 0.0
            && let Some(ss) = st_obj.get("slackened_soul")
        {
            k.slackened_soul_res = j_f64(ss, "soul_res", 0.0);
        }
    }
    k.shrink_to_fit();
    Ok(k)
}

fn opt_ms(d: &Value, ms_key: &str, sec_key: &str, default_ms: i64) -> i64 {
    if let Some(v) = d.get(ms_key).filter(|x| !x.is_null()) {
        v.as_i64()
            .or_else(|| v.as_f64().map(|f| f as i64))
            .unwrap_or(default_ms)
    } else if let Some(v) = d.get(sec_key).filter(|x| !x.is_null()) {
        gmath::ms(v.as_f64().unwrap_or(0.0))
    } else {
        default_ms
    }
}

fn read_f64_vec(d: &Value, key: &str) -> Vec<f64> {
    d.get(key)
        .and_then(Value::as_array)
        .map(|arr| arr.iter().map(|v| v.as_f64().unwrap_or(0.0)).collect())
        .unwrap_or_default()
}

/// Unpacks `PREP_CHOICES` into `dst`.
pub fn unpack_prep_choices_map(
    pc_v: &Value,
    dst: &mut sim_core::OrdMap<String, PrepChoiceSpec>,
) -> Result<(), String> {
    let Some(obj) = pc_v.as_object() else {
        return Ok(());
    };
    for (src_id, spec) in obj {
        if !spec.is_object() {
            continue;
        }
        let mut ps = PrepChoiceSpec {
            life_val_key: spec
                .get("life_val_key")
                .and_then(Value::as_str)
                .unwrap_or("val")
                .to_owned(),
            sets_life_value: j_str(spec, "sets_life_value").to_owned(),
            easy_trial_effect: j_str(spec, "easy_trial_effect").to_owned(),
            easy_trial_max_picks: j_i64(spec, "easy_trial_max_picks", 0) as i32,
            max_bonus_picks: j_i64(spec, "max_bonus_picks", 0) as i32,
            clamp_int_range: j_bool(spec, "clamp_int_range", false),
            has_min: spec.get("min").is_some_and(|v| !v.is_null()),
            min_val: j_i64(spec, "min", 0) as i32,
            has_max: spec.get("max").is_some_and(|v| !v.is_null()),
            max_val: j_i64(spec, "max", 0) as i32,
            ..PrepChoiceSpec::default()
        };
        if let Some(arr) = spec
            .get("allowed_situations")
            .or_else(|| spec.get("situations"))
            .and_then(Value::as_array)
        {
            for e in arr {
                if let Some(s) = e.as_str() {
                    ps.allowed_situations.push(s.to_owned());
                }
            }
        }
        if let Some(olv) = spec.get("option_life_vals").and_then(Value::as_object) {
            for (ok, ov) in olv {
                if let Some(n) = ov.as_f64() {
                    ps.option_life_vals.insert(ok.clone(), n);
                }
            }
        }
        if let Some(omv) = spec.get("option_mods").and_then(Value::as_object) {
            for (ok, md) in omv {
                if let Some(mobj) = md.as_object() {
                    let mut kvs = Vec::new();
                    for (mks, mv) in mobj {
                        let mk = parse_mod_key(mks)
                            .ok_or_else(|| format!("prep_choices {src_id}.{ok}: unknown {mks}"))?;
                        kvs.push(ModKV {
                            key: mk,
                            val: val_as_f64_or_bool(mv),
                        });
                    }
                    ps.option_mods.insert(ok.clone(), kvs);
                }
            }
        }
        if let Some(ppm) = spec.get("per_pick_mods").and_then(Value::as_object) {
            for (mks, mv) in ppm {
                let mk = parse_mod_key(mks)
                    .ok_or_else(|| format!("prep_choices {src_id}: unknown {mks}"))?;
                ps.per_pick_mods.push(ModKV {
                    key: mk,
                    val: val_as_f64_or_bool(mv),
                });
            }
        }
        dst.insert(src_id.clone(), ps);
    }
    Ok(())
}
