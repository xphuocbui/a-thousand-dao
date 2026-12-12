"""Packing helpers translating Python engine.py constants and Build records into
the normalized JSON schema consumed by native/fight_core/src/pack_common.hpp.

Stdlib only (works under `python -I`).
"""
import json
import math

DTYPES_LIST = ("phys", "elem", "fire", "cold", "lightning", "force", "chaos", "soul", "light")
ELEMENTS_LIST = ("", "fire", "water", "earth", "metal", "wood", "ice", "thunder", "wind", "light", "dark")

STANDARD_TAGS = (
    "hit", "over_time", "curse", "ward", "art", "artifact", "talisman", "formation", "companion", "basic",
    "quick", "slow", "cheap", "costly", "sword", "palm", "seal", "beast", "song", "bow", "mist", "pierce",
    "lock", "poison", "cleanse", "escape", "bleed", "burn", "trigger", "return",
    "movement", "rekindled", "tick", "composed", "pressing", "field", "phu_bao", "heal", "buff", "debuff",
    "hoa", "thuy", "tho", "kim", "moc", "bang", "loi", "phong", "quang", "am",
    "saber", "spear", "feint", "forbidden", "demonic", "ghost", "undead", "creature",
    "domain", "landscape", "pill", "artifact_active",
)

WARD_MODEL_ID = {
    "drain": 0,
    "per_hit": 1,
    "reserved": 2,
    "cast": 3,
}

SIDE_READS = frozenset((
    "hp_share", "hp_missing_share", "qi_share", "qi_missing_share", "distinct_statuses", "fired",
    "curses", "cleansable", "ward_paid", "body_shield_share", "boss", "tam_ma", "state.any",
    "buff_elements", "evade", "since_hit", "hp_max_lead", "composed", "composed_time", "pressing",
    "foe_pressed", "since_act", "field_up", "broken", "wounded", "ward_share", "ward_peak",
    "ward_of_peak", "divine_sense_lead",
    "weapon_count", "sword_count", "active_art_count", "art_speed_deficit",
    "overcap_res", "qi_max_bonus_pct", "incomplete_sets", "untaught_variant",
))

FIRE_LOG_MS = 30000

OVERRIDE_FIELD_MAP = {
    "c_art": "c",
    "c": "c",
    "statuses": "statuses",
    "buff": "buff",
    "debuff": "debuff",
    "split": "split",
    "convert": "convert",
    "bypass": "bypass",
    "c_heal": "heal",
    "heal": "heal",
    "qi_restore": "qi_restore",
    "cleanse": "cleanse",
    "soul_part": "soul_part",
    "dtype": "dtype",
    "kind": "dtype",
    "tags": "tags",
}


def _ms(sec):
    return int(math.floor(float(sec) * 1000.0 + 0.5))


def _to_plain(v):
    if isinstance(v, tuple):
        return [_to_plain(x) for x in v]
    if isinstance(v, list):
        return [_to_plain(x) for x in v]
    if isinstance(v, dict):
        return {str(k): _to_plain(val) for k, val in v.items()}
    if isinstance(v, set):
        return sorted(_to_plain(x) for x in v)
    return v


def constants_fingerprint(E):
    """Fast deterministic fingerprint of mutable engine constants tables.

    Invalidates the native FcConstants* cache automatically when callers such as
    equalfit.py mutate engine.BUFF / engine.DEBUFF / engine.K in place.
    """
    payload = {
        "K": {k: (list(v) if isinstance(v, tuple) else v) for k, v in E.K.items()},
        "U": list(E.U),
        "SUPP": list(E.SUPP),
        "BLOCK_UNIT": list(E.BLOCK_UNIT),
        "REALM_LIFESPAN": [float(x) for x in getattr(E, "REALM_LIFESPAN", ())],
        "BUFF": E.BUFF,
        "DEBUFF": E.DEBUFF,
        "STATUS": E.STATUS,
        "TICK_TYPE": E.TICK_TYPE,
        "ELEM_TYPE": E.ELEM_TYPE,
        "REQUEST_TAGS": list(E._C.get("REQUEST_TAGS", ["tribulation"])),
        "PREP_CHOICES": _to_plain(E._C.get("PREP_CHOICES", {})),
    }
    return json.dumps(payload, sort_keys=True, separators=(",", ":"))


def constants_to_dict(E):
    """Pack engine module constants into the exact dict schema expected by
    fc::pack::unpack_constants() in native/fight_core/src/pack_common.hpp.
    """
    K = E.K
    STATUS = E.STATUS
    req_tags = []
    for rt in E._C.get("REQUEST_TAGS", ["tribulation"]):
        rts = str(rt)
        if rts and rts not in req_tags:
            req_tags.append(rts)

    seen_tags = set()
    for seq in (DTYPES_LIST, ELEMENTS_LIST, STATUS.keys(), req_tags, STANDARD_TAGS):
        for t in seq:
            ts = str(t)
            if ts:
                seen_tags.add(ts)
    for sdef in STATUS.values():
        if isinstance(sdef, dict):
            for stg in (sdef.get("tags") or ()):
                stgs = str(stg)
                if stgs:
                    seen_tags.add(stgs)
            if sdef.get("tag"):
                seen_tags.add(str(sdef["tag"]))
    all_tags = sorted(seen_tags)

    sleep_def = STATUS.get("sleep") if isinstance(STATUS.get("sleep"), dict) else {}
    drunk_def = STATUS.get("drunk") if isinstance(STATUS.get("drunk"), dict) else {}

    d = {
        "fatigue_start": float(K["fatigue_start"]),
        "fatigue_units": float(K["fatigue_units"]),
        "fatigue_pow": float(K["fatigue_pow"]),
        "time_limit": float(K["time_limit"]),
        "fatigue_by_realm": bool(K["fatigue_by_realm"]),
        "health_mult": float(K["health_mult"]),
        "regen_base": float(K["regen_base"]),
        "regen_k": float(K["regen_k"]),
        "cost_scale": float(K["cost_scale"]),
        "drain_scale": float(K["drain_scale"]),
        "cooldown_min": float(K["cooldown_min"]),
        "basic_cooldown": float(K["basic_cooldown"]),
        "pulse": float(K["pulse"]),
        "bypass_cap": float(K["bypass_cap"]),
        "avoid_budget": float(K.get("avoid_budget", 2)),
        "pierce_cap": float(K["pierce_cap"]),
        "health_units": float(K["health_units"]),
        "qi_units": float(K["qi_units"]),
        "cost_red_cap": float(K["cost_red_cap"]),
        "reserve_cap": float(K["reserve_cap"]),
        "pay_keep_health": float(K["pay_keep_health"]),
        "min_hit": float(K["min_hit"]),
        "crit_cap": float(K["crit_cap"]),
        "evade_cap": float(K["evade_cap"]),
        "recharge_delay": float(K["recharge_delay"]),
        "shield_recharge": float(K["shield_recharge"]),
        "min_batch": float(K["min_batch"]),
        "curse_duration_max": float(K["curse_duration_max"]),
        "slowed_time_pct": float(K["slowed_time_pct"]),
        "status_chance_min": float(K["status_chance_min"]),
        "status_chance_max": float(K["status_chance_max"]),
        "purity_stack_power": float(K["purity_stack_power"]),
        "water_ice_share": float(K["water_ice_share"]),
        "cleanse_min_stacks": float(K["cleanse_min_stacks"]),
        "trig_cap": int(K["trig_cap"]),
        "trig_depth": int(K["trig_depth"]),
        "trig_budget": float(K["trig_budget"]),
        "trig_floor_u": float(K["trig_floor_u"]),
        "delay_window": float(K["delay_window"]),
        "delay_window_ms": _ms(K["delay_window"]),
        "delay_falloff": float(K["delay_falloff"]),
        "summon_c": float(K["summon_c"]),
        "summon_for": float(K["summon_for"]),
        "injury_every": float(K["injury_every"]),
        "refuse_down_health": float(K["refuse_down_health"]),
        "soul_beta": float(K["soul_beta"]),
        "rho_min": float(K["rho_min"]),
        "soul_cap": float(K["soul_cap"]),
        "soul_lockout": float(K["soul_lockout"]),
        "curse_heal_taken_max": float(K["curse_heal_taken_max"]),
        "curse_cost_raise_max": float(K.get("curse_cost_raise_max", 0.5)),
        "curse_drain_raise_max": float(K.get("curse_drain_raise_max", 0.5)),
        "c_comp_cap": float(K.get("c_comp_cap", 1.0)),
        "broken_threshold": float(K["broken_threshold"]),
        "escape_realm_step": float(K["escape_realm_step"]),
        "escape_lock_penalty": float(K["escape_lock_penalty"]),
        "escape_min": float(K["escape_min"]),
        "escape_max": float(K["escape_max"]),
        "stops_cap_chaos": float(K.get("stops_cap_chaos", 0.5)),
        "stops_cap_soul": float(K.get("stops_cap_soul", 0.3)),
        "sundered_res_pts": float(STATUS["sundered"]["res_pts"]),
        "exposed_res_all": float(STATUS["exposed"]["res_all"]),
        "leaking_bill_up": float(STATUS["leaking_ward"]["bill_up"]),
        "heavy_cost_up": float(STATUS["heavy_breath"]["cost_up"]),
        "stagnation_dampen": float(STATUS["stagnation"]["regen_dampen"]),
        "withering_heal_taken": float(STATUS["withering"]["heal_taken"]),
        "slackened_soul_res": float(STATUS["slackened_soul"]["soul_res"]),
        "curse_slots": int(K["curse_slots"]),
        "slowed_cap": int(STATUS["slowed_time"]["cap"]),
        "fire_log_ms": float(FIRE_LOG_MS),
        "pulse_ms": _ms(K["pulse"]),
        "time_limit_ms": _ms(K["time_limit"]),
        "fatigue_start_ms": _ms(K["fatigue_start"]),
        "cooldown_min_ms": _ms(K["cooldown_min"]),
        "recharge_delay_ms": _ms(K["recharge_delay"]),
        "soul_lockout_ms": _ms(K["soul_lockout"]),
        "escape_channel_ms": _ms(K["escape_channel"]),
        "fight_hour_ms": _ms(K["fight_hour"]),
        "lost_last_keep_ms": _ms(K["lost_last_keep"]),
        "composed_after_ms": _ms(K["composed_after"]),
        "pressing_after_ms": _ms(K["pressing_after"]),
        "act_window_ms": _ms(K["act_window"]),
        "sleep_wake_cut": float(sleep_def.get("wake_cut", 0.2)),
        "drunk_slow": float(drunk_def.get("slow", 0.08)),
        "drunk_acc_down": float(drunk_def.get("acc_down", 0.1)),
        "drunk_water_taken_at": float(drunk_def.get("water_taken_at", 3.0)),
        "drunk_water_taken": float(drunk_def.get("water_taken", 0.1)),
        "realm_def": [float(x) for x in K["realm_def"]],
        "u": [float(x) for x in E.U],
        "supp": [float(x) for x in E.SUPP],
        "block_unit": [float(x) for x in E.BLOCK_UNIT],
        "realm_lifespan": [float(x) for x in getattr(E, "REALM_LIFESPAN", ())],
        "layer_caps": [float(x) for x in K["layer_caps"]],
        "l1_soft": [float(x) for x in K["l1_soft"]],
        "body_as_l3_pts": [float(x) for x in K.get("body_as_l3_pts", (35.0, 50.0, 70.0, 95.0, 125.0))],
        "carried_ground_shares": [float(x) for x in K.get("carried_ground_shares", (1.0, 0.7, 0.5))],
        "prep_choices": _to_plain(E._C.get("PREP_CHOICES", {})),
        "dtypes": list(DTYPES_LIST),
        "elements": list(ELEMENTS_LIST),
        "request_tags": req_tags,
        "tags": all_tags,
        "buff": _to_plain(E.BUFF),
        "debuff": _to_plain(E.DEBUFF),
        "tick_type": _to_plain(E.TICK_TYPE),
        "elem_type": _to_plain(E.ELEM_TYPE),
        "status": _to_plain(STATUS),
    }
    return d


def parse_read(key, err_cls=ValueError):
    """Parse an Effects rule 5 readable string into pack_common's ReadDef dict."""
    s = str(key)
    if s == "time":
        return {"side": 2, "key": "time", "param": "", "window_ms": 0, "what": ""}
    if s.startswith("event."):
        return {"side": 2, "key": "event", "param": s[6:], "window_ms": 0, "what": ""}
    if s.startswith("tag."):
        return {"side": 2, "key": "tag", "param": s[4:], "window_ms": 0, "what": ""}
    if s.startswith("cycle."):
        p = s[6:]
        try:
            n = int(p)
        except ValueError:
            raise err_cls("read %r: cycle.<n> needs integer n >= 1" % s)
        if n < 1:
            raise err_cls("read %r: cycle.<n> needs n >= 1" % s)
        return {"side": 2, "key": "cycle", "param": p, "window_ms": n, "what": ""}

    side_s, sep, k = s.partition(".")
    if not sep or side_s not in ("own", "foe"):
        raise err_cls("unknown readable %r" % s)
    side = 0 if side_s == "own" else 1

    if k in SIDE_READS:
        return {"side": side, "key": k, "param": "", "window_ms": 0, "what": ""}
    if k.startswith("tech_layer."):
        return {"side": side, "key": "tech_layer", "param": k[11:], "window_ms": 0, "what": ""}
    if k.startswith("layer."):
        p = k[6:]
        if p not in ("L1", "L2", "L3", "L4", "L5"):
            raise err_cls("read %r: unknown layer %r" % (s, p))
        return {"side": side, "key": "layer", "param": p, "window_ms": 0, "what": ""}
    if k.startswith("has_tag."):
        p = k[8:]
        if not p:
            raise err_cls("read %r: missing tag" % s)
        return {"side": side, "key": "has_tag", "param": p, "window_ms": 0, "what": ""}
    if k.startswith("life."):
        p = k[5:]
        if not p:
            raise err_cls("read %r: missing life key" % s)
        return {"side": side, "key": "life", "param": p, "window_ms": 0, "what": ""}
    if k.startswith("overcap_res."):
        return {"side": side, "key": "overcap_res", "param": k[12:], "window_ms": 0, "what": ""}
    if k.startswith("stack."):
        return {"side": side, "key": "buff", "param": k[6:], "window_ms": 0, "what": ""}
    for pre in ("buff.", "debuff.", "status.", "counter.", "state.", "since.", "step."):
        if k.startswith(pre):
            return {"side": side, "key": pre[:-1], "param": k[len(pre):], "window_ms": 0, "what": ""}
    if k.startswith("lost_last."):
        parts = k.split(".")
        if len(parts) != 3 or parts[1] not in ("hp", "qi"):
            raise err_cls("read %r: expected lost_last.<hp|qi>.<seconds>" % s)
        return {"side": side, "key": "lost_last", "param": parts[1], "window_ms": _ms(float(parts[2])), "what": ""}
    for pre_h in ("counter_hours.", "counter_this_hour."):
        if k.startswith(pre_h):
            return {"side": side, "key": pre_h[:-1], "param": k[len(pre_h):], "window_ms": 0, "what": ""}
    if k.startswith("fired_within."):
        parts = k.split(".")
        if len(parts) < 3 or parts[2] not in ("all", "tag", "group", "art"):
            raise err_cls("read %r: expected fired_within.<seconds>.<all|tag|group|art>[.<value>]" % s)
        return {
            "side": side,
            "key": "fired_within",
            "param": ".".join(parts[3:]),
            "window_ms": _ms(float(parts[1])),
            "what": parts[2],
        }
    raise err_cls("unknown readable %r" % s)


def pack_cond(c, err_cls=ValueError):
    if not isinstance(c, dict):
        raise err_cls("condition must be a dict, got %r" % (c,))
    if "any" in c:
        return {
            "is_any": True,
            "any": [pack_cond(x, err_cls) for x in c["any"]],
            "read": {},
            "op": ">=",
            "value": 0.0,
        }
    if c.get("is_any"):
        return {
            "is_any": True,
            "any": [pack_cond(x, err_cls) for x in c.get("any", [])],
            "read": {},
            "op": ">=",
            "value": 0.0,
        }
    rd = c.get("read")
    if isinstance(rd, dict):
        packed_rd = rd
    else:
        packed_rd = parse_read(rd, err_cls)
    return {
        "is_any": False,
        "any": [],
        "read": packed_rd,
        "op": str(c.get("op", ">=")),
        "value": float(c.get("value", 0.0)),
    }


def pack_scale(sc, err_cls=ValueError):
    rd = sc.get("read")
    packed_rd = rd if isinstance(rd, dict) else parse_read(rd, err_cls)
    has_cap = sc.get("cap") is not None
    return {
        "read": packed_rd,
        "per": float(sc.get("per", 1.0)),
        "do_floor": bool(sc.get("floor", sc.get("do_floor", True))),
        "has_cap": has_cap,
        "cap": float(sc["cap"]) if has_cap else 0.0,
    }


def pack_action(act, err_cls=ValueError):
    """Pack a single Python action `{verb: arg}` into pack_common's `{verb, arg, then, otherwise}`."""
    if not isinstance(act, dict):
        raise err_cls("action must be a dict, got %r" % (act,))
    if "verb" in act and ("arg" in act or "then" in act or "otherwise" in act):
        # Already in normalized form
        return {
            "verb": str(act["verb"]),
            "arg": _to_plain(act.get("arg", {})),
            "then": [pack_action(x, err_cls) for x in act.get("then", [])],
            "otherwise": [pack_action(x, err_cls) for x in act.get("otherwise", [])],
        }
    if len(act) != 1:
        raise err_cls("one verb per action, got %r" % (list(act.keys()),))
    (verb, raw_arg), = act.items()
    verb = str(verb)
    then_arr = []
    otherwise_arr = []
    if verb == "consume" and isinstance(raw_arg, dict):
        then_arr = [pack_action(x, err_cls) for x in raw_arg.get("then", [])]
        arg_out = _to_plain({k: v for k, v in raw_arg.items() if k != "then"})
    elif verb == "meter" and isinstance(raw_arg, dict):
        then_arr = [pack_action(x, err_cls) for x in raw_arg.get("success", [])]
        otherwise_arr = [pack_action(x, err_cls) for x in raw_arg.get("failure", [])]
        arg_out = _to_plain({k: v for k, v in raw_arg.items() if k not in ("success", "failure")})
    elif verb == "cull":
        arg_out = float(raw_arg)
    elif verb == "burn_pill":
        if isinstance(raw_arg, dict):
            arg_out = _to_plain(raw_arg)
            bmode = arg_out.get("belt_effect")
            if bmode is not None:
                bmode_s = str(bmode).strip().lower()
                if bmode_s not in ("heal_hp_pct", "gain_qi_pct", "cleanse_debuffs", "soul_shield_pct"):
                    raise err_cls("burn_pill: unknown belt_effect %r" % (bmode,))
                arg_out["belt_effect"] = bmode_s
                arg_out["value"] = float(arg_out.get("value", 0.0))
        else:
            arg_out = _to_plain(raw_arg)
    else:
        arg_out = _to_plain(raw_arg)
    return {
        "verb": verb,
        "arg": arg_out,
        "then": then_arr,
        "otherwise": otherwise_arr,
    }


def pack_status_spec(sd):
    extra = {}
    if isinstance(sd.get("extra"), dict):
        for k, v in sd["extra"].items():
            extra[str(k)] = _to_plain(v)
    for ek in ("dur", "cap", "layer", "tag", "crossing", "no_lockout", "every", "cleanse_resist", "dur_stack", "dtype"):
        if ek in sd:
            extra[ek] = _to_plain(sd[ek])
    return {
        "id": str(sd["id"]),
        "stacks": float(sd["stacks"]) if sd.get("stacks") is not None else 1.0,
        "chance": float(sd["chance"]) if sd.get("chance") is not None else 1.0,
        "extra": extra,
    }


def pack_art_base(a):
    """Pack an engine.Art's base fields into pack_common's unpack_art_base dict."""
    conv = a.convert or {}
    c_share = float(conv.get("share", 0.0))
    c_to = str(conv.get("to", "")) if c_share != 0.0 else ""

    buff_n = float(a.buff[0]) if a.buff else 0.0
    buff_dur = float(a.buff[1]) if (a.buff and len(a.buff) >= 2 and a.buff[1] is not None) else -1.0
    debuff_n = float(a.debuff[0]) if a.debuff else 0.0
    debuff_dur = float(a.debuff[1]) if (a.debuff and len(a.debuff) >= 2 and a.debuff[1] is not None) else -1.0

    return {
        "id": str(a.name),
        "element": str(a.element),
        "dtype": str(a.dtype),
        "c": float(a.c),
        "cost": float(a.cost),
        "cd": float(a.cd),
        "m_mult": float(a.m_mult),
        "charges": int(a.charges),
        "heal": float(a.heal),
        "qi_restore": float(a.qi_restore),
        "hp_cost": float(a.hp_cost),
        "bypass": float(a.bypass),
        "convert_to": c_to,
        "convert_share": c_share,
        "buff_n": buff_n,
        "buff_dur": buff_dur,
        "debuff_n": debuff_n,
        "debuff_dur": debuff_dur,
        "cleanse": int(a.cleanse),
        "soul_pct": float(a.soul_pct),
        "soul_part": float(a.soul_part),
        "escape": float(a.escape),
        "node_speed_pct": float(getattr(a, "node_speed_pct", 0.0)),
        "node_cost_pct": float(getattr(a, "node_cost_pct", 0.0)),
        "split": [float(x) for x in (a.split or ())],
        "pool": str(a.pool),
        "group": str(a.group),
        "tags": [str(t) for t in (a.tags or ()) if str(t)],
        "statuses": [pack_status_spec(s) for s in (a.statuses or ())],
        "movement_counter": str(a.movement_counter),
        "is_talisman": bool(a.is_talisman),
        "talisman_tier": int(a.talisman_tier),
        "talisman_stock": int(a.talisman_stock),
        "talisman_ward_s": float(a.talisman_ward_s),
        "talisman_ward_dur": float(a.talisman_ward_dur),
        "talisman_cleanse_share": float(a.talisman_cleanse_share),
        "talisman_cleanse_curses": int(a.talisman_cleanse_curses),
        "talisman_template": str(a.talisman_template),
        "talisman_free_slot": bool(a.talisman_free_slot),
        "talisman_cost_cd_mult": float(a.talisman_cost_cd_mult),
        "free_slot_kind": str(getattr(a, "free_slot_kind", "") or ""),
        "extra_elements": [str(e) for e in (getattr(a, "extra_elements", None) or ()) if str(e)],
        "is_common_rolled": bool(getattr(a, "is_common_rolled", False)),
        "adapted_copy": bool(getattr(a, "adapted_copy", False)),
    }


def _pack_override(spec, err_cls):
    keys = []
    fields = {}
    for k, v in spec.items():
        if k not in OVERRIDE_FIELD_MAP:
            continue
        keys.append(k)
        target = OVERRIDE_FIELD_MAP[k]
        if target in ("c", "bypass", "heal", "qi_restore", "soul_part"):
            fields[k] = float(v)
        elif target == "cleanse":
            fields[k] = int(v)
        elif target == "dtype":
            fields[k] = str(v)
        elif target == "split":
            fields[k] = [float(x) for x in v]
        elif target in ("buff", "debuff"):
            seq = list(v) if v else []
            bn = float(seq[0]) if len(seq) > 0 else 0.0
            bdur = -1.0 if (len(seq) < 2 or seq[1] is None) else float(seq[1])
            fields[k] = [bn, bdur]
        elif target == "convert":
            if not v:
                fields[k] = {"to": "", "share": 0.0}
            else:
                share = float(v.get("share", 0.0))
                to = str(v.get("to", "")) if share != 0.0 else ""
                fields[k] = {"to": to, "share": share}
        elif target == "tags":
            fields[k] = [str(t) for t in v if str(t)]
        elif target == "statuses":
            fields[k] = [pack_status_spec(s) for s in v]
        else:
            raise err_cls("unsupported override field %r" % k)
    return {
        "keys": keys,
        "fields": fields,
        "c_mult": float(spec.get("c_mult", 1.0)),
        "has_c_mult": "c_mult" in spec,
        "add_statuses": [pack_status_spec(s) for s in spec.get("add_statuses", [])],
    }


def _pack_phu_bao(pb, err_cls):
    if not pb:
        return {}
    pb_id = str(pb.get("id", "phu_bao"))
    pb_dtype = str(pb.get("dtype", "phys"))
    pb_elem = str(pb.get("element", ""))
    raw_parts = pb.get("parts")
    if raw_parts:
        parts = [[float(pt[0]), str(pt[1]), str(pt[2])] for pt in raw_parts]
    else:
        parts = [[1.0, pb_dtype, pb_elem]]
    raw_tags = pb.get("tags", ("talisman", "hit"))
    tags = [str(t) for t in raw_tags if str(t)]
    ready_cd = float(pb.get("ready_cd", 2.5))
    return {
        "id": pb_id,
        "tier": int(pb.get("tier", 2)),
        "c_pb": float(pb.get("c_pb", 3.0)),
        "M_pb": float(pb.get("M_pb", pb.get("m_pb", 45.0))),
        "dtype": pb_dtype,
        "element": pb_elem,
        "parts": parts,
        "tags": tags,
        "armed": bool(pb.get("armed", False)),
        "unarmed_reason": str(pb.get("unarmed_reason", "Safety Latch SAFE")),
        "ready_cd": ready_cd,
        "ready_cd_ms": int(pb["ready_cd_ms"]) if pb.get("ready_cd_ms") is not None else _ms(ready_cd),
        "windup_ms": int(pb.get("windup_ms", 0)),
        "qi_share": float(pb.get("qi_share", 0.0)),
        "blood_ratio": float(pb.get("blood_ratio", 0.50)),
        "uses_per_fight": int(pb.get("uses_per_fight", 1)),
        "neg_dmg_mult": float(pb.get("neg_dmg_mult", 1.0)),
        "in_formation": bool(pb.get("in_formation", False)),
        "guards": [pack_cond(g, err_cls) for g in (pb.get("guards") or ())],
        "gate_conds": [pack_cond(g, err_cls) for g in (pb.get("gate_conds") or ())],
    }


def profile_to_dict(b, E):
    """Pack an engine.Build into the exact dict schema expected by
    fc::pack::unpack_profile() in native/fight_core/src/pack_common.hpp.
    """
    err_cls = E.EngineError
    ev_alias = E.EVENT_ALIAS

    has_batch_ended = any(
        ev_alias.get(e.get("on"), e.get("on")) == "batch_ended"
        for e in (b.effects or ())
    )

    states_dict = {}
    state_start = ""
    for st in (b.states or ()):
        sid = str(st["id"])
        if st.get("start") and not state_start:
            state_start = sid
        st_out = {
            "mods": {str(mk): float(mv) for mk, mv in (st.get("mods") or {}).items()},
            "suppress": [str(aid) for aid in (st.get("suppress") or ())],
            "tags": [str(tg) for tg in (st.get("tags") or ()) if str(tg)],
            "override_element": str(st.get("override_element") or ""),
            "start": bool(st.get("start", False)),
        }
        if st.get("stance_group"):
            st_out["stance_group"] = str(st["stance_group"])
        if st.get("coexists_with") is not None:
            st_out["coexists_with"] = _to_plain(st["coexists_with"])
        states_dict[sid] = st_out

    cdef_dict = {}
    for cd in (b.counters or ()):
        cid = str(cd["id"])
        cap_v = cd.get("cap")
        has_cap = cap_v is not None
        raw_up = cd.get("upkeep")
        upkeep_out = {}
        if isinstance(raw_up, dict) and raw_up:
            upkeep_out = {
                "pool": str(raw_up.get("pool", "qi")),
                "per_stack": float(raw_up.get("per_stack", 0.0)),
            }
        cdef_dict[cid] = {
            "cap": float(cap_v) if has_cap else -1.0,
            "has_cap": has_cap,
            "each_for": float(cd["each_for"]) if cd.get("each_for") is not None else 0.0,
            "decay_per_pulse": float(cd["decay_per_pulse"]) if cd.get("decay_per_pulse") is not None else 0.0,
            "decay_share": float(cd["decay_share"]) if cd.get("decay_share") is not None else 0.0,
            "growing": bool(cd.get("growing", False)),
            "upkeep": upkeep_out,
        }

    effects_arr = []
    for e in (b.effects or ()):
        on_s = str(ev_alias.get(e.get("on"), e.get("on")))
        lim = e.get("limit") or {}
        held_raw = e.get("held")
        held = isinstance(held_raw, dict)
        held_until = str(ev_alias.get(held_raw.get("until", ""), held_raw.get("until", ""))) if held else ""
        held_cap = float(held_raw["cap"]) if (held and held_raw.get("cap") is not None) else -1.0
        sc_raw = e.get("scale")
        has_scale = isinstance(sc_raw, dict) and bool(sc_raw)
        effects_arr.append({
            "id": str(e["id"]),
            "on": on_s,
            "filter": _to_plain(e.get("filter") or {}),
            "conds": [pack_cond(c, err_cls) for c in (e.get("if") or ())],
            "scale": pack_scale(sc_raw, err_cls) if has_scale else {},
            "has_scale": has_scale,
            "per_fight": int(lim["per_fight"]) if "per_fight" in lim else -1,
            "per_pulse": int(lim["per_pulse"]) if "per_pulse" in lim else -1,
            "cooldown": float(lim["cooldown"]) if "cooldown" in lim else -1.0,
            "per_firing": int(lim["per_firing"]) if "per_firing" in lim else -1,
            "scale_per_pulse": float(lim["scale_per_pulse"]) if "scale_per_pulse" in lim else -1.0,
            "chance": float(e.get("chance", 1.0)),
            "held": held,
            "held_until": held_until,
            "held_cap": held_cap,
            "actions": [pack_action(act, err_cls) for act in (e.get("do") or ())],
        })

    sp = [float(E.stack_power(b, el, kind)) for kind in ("buff", "debuff") for el in ELEMENTS_LIST]
    has_sdur = bool(b.stack_dur)
    sdp = [float(E.stack_pct(b.stack_dur, el, kind)) for kind in ("buff", "debuff") for el in ELEMENTS_LIST] if has_sdur else []

    shields_arr = []
    for s in (b.shields or ()):
        shields_arr.append({
            "size": float(s.size),
            "standing": bool(s.standing),
            "pieces": int(s.pieces),
            "floor_share": float(s.floor),
            "stops": {str(k): float(v) for k, v in (s.stops or {}).items()},
        })

    wards_arr = []
    for w in (b.wards or ()):
        raw_m = w.get("model", "drain")
        if isinstance(raw_m, int):
            mid = raw_m
        else:
            if raw_m not in WARD_MODEL_ID:
                raise err_cls("ward has unknown model %r" % (raw_m,))
            mid = WARD_MODEL_ID[raw_m]
        wards_arr.append({
            "model": mid,
            "payload": {str(k): float(v) for k, v in (w.get("payload") or {}).items()},
            "block": float(w.get("block", 0.0)),
            "shield": float(w.get("shield", 0.0)),
            "cost": float(w.get("cost", 0.0)),
            "drain": float(w.get("drain", 0.0)),
            "cooldown": float(w.get("cooldown", 5.0)),
            "up": float(w.get("up", 3.0)),
            "evade": float(w.get("evade", 0.0)),
        })

    def _pack_arts_seq(seq):
        out = []
        for a in (seq or ()):
            ad = pack_art_base(a)
            ad["guards"] = [pack_cond(g, err_cls) for g in (a.guards or ())]
            ad["movements"] = [
                {
                    "n": int(mv.get("n", 0)),
                    "do": [pack_action(act, err_cls) for act in (mv.get("do") or ())],
                    "effect_id": "%s-movement" % a.name,
                }
                for mv in (a.movements or ())
            ]
            steps_out = []
            for sd in (a.steps or ()):
                step_art = E.override(a, sd)
                steps_out.append({
                    "conds": [pack_cond(c, err_cls) for c in (sd.get("unlock") or sd.get("conds") or ())],
                    "hp_cost": float(sd.get("hp_cost", 0.0)),
                    "pay": [pack_action(act, err_cls) for act in (sd.get("pay") or ())],
                    "pay_effect_id": "%s-step" % a.name,
                    "art": pack_art_base(step_art),
                })
            ad["steps"] = steps_out
            emp_out = []
            for em in (a.empower or ()):
                emp_out.append({
                    "conds": [pack_cond(c, err_cls) for c in (em.get("if") or em.get("conds") or ())],
                    "pay": [pack_action(act, err_cls) for act in (em.get("pay") or ())],
                    "pay_effect_id": "%s-empower" % a.name,
                    "override": _pack_override(em, err_cls),
                })
            ad["empower"] = emp_out
            out.append(ad)
        return out

    arts_arr = _pack_arts_seq(b.arts)
    alt_arts_arr = _pack_arts_seq(getattr(b, "alt_arts", None))

    comps_arr = []
    default_cd = float(E.K["basic_cooldown"])
    for c in (b.companions or ()):
        comps_arr.append({
            "c": float(c.get("c", 0.0)),
            "dtype": str(c.get("dtype", "phys")),
            "cd": float(c.get("cd", default_cd)),
            "comp_id": str(c.get("comp_id", "")),
            "tags": [str(t) for t in (c.get("tags") or ()) if str(t)],
        })

    pill_out = {}
    if b.pill:
        pill_out = {
            "element": str(b.pill.get("element", "")),
            "grade": int(b.pill.get("grade", 1)),
            "fail": float(b.pill.get("fail", 0.0)),
        }

    meters_out = {
        str(mid): {"start": float(mv.get("start", 0.0)), "p": float(mv.get("p", 0.0))}
        for mid, mv in (b.meters or {}).items()
    }
    tech_layers_out = {str(tid): int(lv) for tid, lv in (b.tech_layers or {}).items()}
    feeds_raw = getattr(b, "feeds", None) or ()
    feeds_arr = [[int(f[0]), int(f[1]), int(f[2])] for f in feeds_raw]

    return {
        "realm": int(b.realm),
        "m": float(b.M),
        "n_body": float(b.n_body),
        "n_qi": float(b.n_qi),
        "crit": float(b.crit),
        "crit_mult": float(b.crit_mult),
        "evade": float(b.evade),
        "acc": float(b.acc),
        "body_shield": float(b.body_shield),
        "ward_pts": float(b.ward_pts),
        "ward_layer": float(b.ward_layer),
        "drain": float(b.drain),
        "block": float(b.block),
        "body_pts": float(b.body_pts),
        "body_block": float(b.body_block),
        "bs_mult": float(b.bs_mult),
        "regen_bonus": float(b.regen_bonus),
        "hregen": float(b.hregen),
        "healing": float(b.healing),
        "cost_red": float(b.cost_red),
        "hp_pay": float(b.hp_pay),
        "gain_on_hit": float(b.gain_on_hit),
        "leech_qi": float(b.leech_qi),
        "leech_hp": float(b.leech_hp),
        "reserved": float(b.reserved),
        "stage_mult": float(b.stage_mult),
        "art_speed_pct": float(b.art_speed_pct),
        "basic_speed_pct": float(b.basic_speed_pct),
        "opening_haste_pct": float(b.opening_haste_pct),
        "ward_bill_pct": float(b.ward_bill_pct),
        "cleanse_pulse": int(b.cleanse_pulse),
        "cleanse_cost": float(b.cleanse_cost),
        "cleanse_share": float(b.cleanse_share),
        "divine_sense": float(b.divine_sense),
        "soul_res": float(b.soul_res),
        "x_soul": float(b.x_soul),
        "tam_ma": float(b.tam_ma),
        "timer_resist": float(b.timer_resist),
        "basic_coef_add": float(b.basic_coef_add),
        "boss": bool(b.boss),
        "diagram_always": bool(getattr(b, "diagram_always", False)),
        "formation_standing": bool(getattr(b, "formation_standing", False)),
        "base_lifespan": float(getattr(b, "base_lifespan", 0.0)),
        "has_batch_ended_listener": has_batch_ended,
        "refusals": int(b.refusals),
        "pill": pill_out,
        "meters": meters_out,
        "tech_layers": tech_layers_out,
        "tags": [str(t) for t in (getattr(b, "tags", None) or ()) if str(t)],
        "life": {str(lk): float(lv) for lk, lv in (getattr(b, "life", None) or {}).items()},
        "phu_bao": _pack_phu_bao(b.phu_bao, err_cls),
        "feeds": feeds_arr,
        "states": states_dict,
        "state_start": state_start,
        "counter_def": cdef_dict,
        "effects": effects_arr,
        "resist": {str(k): float(v) for k, v in (b.resist or {}).items()},
        "layers": [float(x) for x in b.layers] if b.layers else [],
        "stack_power": sp,
        "stack_dur_has": has_sdur,
        "stack_dur_pct": sdp,
        "stack_alias": {str(k): [str(x) for x in v] for k, v in (b.stack_alias or {}).items()},
        "shields": shields_arr,
        "wards": wards_arr,
        "arts": arts_arr,
        "alt_arts": alt_arts_arr,
        "max_art_slots": int(getattr(b, "max_art_slots", 0) or 0),
        "weapon_count": int(getattr(b, "weapon_count", 0) or 0),
        "sword_count": int(getattr(b, "sword_count", 0) or 0),
        "incomplete_sets": int(getattr(b, "incomplete_sets", 0) or 0),
        "qi_max_bonus_pct": float(getattr(b, "qi_max_bonus_pct", 0.0) or 0.0),
        "untaught_variant_elem": str(getattr(b, "untaught_variant_elem", "") or ""),
        "companions": comps_arr,
    }


def setup_to_dict(setup=None, tags=(), request_tags=None):
    """Normalize fight setup dict + kept request tags for C ABI setup_json."""
    allowed = set(request_tags) if request_tags is not None else None
    out_tags = []
    if setup and setup.get("tags"):
        for t in setup["tags"]:
            ts = str(t)
            if ts and (allowed is None or ts in allowed) and ts not in out_tags:
                out_tags.append(ts)
    for t in (tags or ()):
        ts = str(t)
        if ts and (allowed is None or ts in allowed) and ts not in out_tags:
            out_tags.append(ts)
    return {
        "no_heal": bool((setup or {}).get("no_heal", False)),
        "tags": out_tags,
        "start_health_share": float((setup or {}).get("start_health_share", 1.0)),
        "start_qi_share": float((setup or {}).get("start_qi_share", 1.0)),
    }
