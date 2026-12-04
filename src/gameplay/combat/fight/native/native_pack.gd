class_name NativeFightPack
extends RefCounted
## Packs GDScript [CombatConstants], [FighterProfile], and fight setup dictionaries into the plain-Variant
## boundary payloads consumed by the native [code]FightCore[/code] GDExtension (ADR-0015 Decisions 2 and 7).
##
## Never names any GDExtension class as a static GDScript identifier so a missing DLL cannot cause a parse error;
## every call into [code]FightCore[/code] uses dynamic [method Object.call] on an [Object] / [RefCounted] handle.
## Caches packed handles by [method Object.get_instance_id] paired with a [WeakRef] so immutable constants and
## profiles pack once per instance without leaking freed objects.

## Scalar fields read from [CombatConstants] into the constants payload dictionary.
const K_SCALARS: PackedStringArray = [
	"fatigue_start", "fatigue_units", "fatigue_pow", "time_limit", "health_mult", "regen_base", "regen_k",
	"cost_scale", "drain_scale", "cooldown_min", "basic_cooldown", "pulse", "bypass_cap", "avoid_budget",
	"pierce_cap", "health_units", "qi_units", "cost_red_cap", "reserve_cap", "pay_keep_health", "min_hit",
	"crit_cap", "evade_cap", "recharge_delay", "shield_recharge", "min_batch", "curse_duration_max",
	"slowed_time_pct", "status_chance_min", "status_chance_max", "purity_stack_power", "water_ice_share",
	"cleanse_min_stacks", "trig_cap", "trig_depth", "trig_budget", "trig_floor_u", "delay_window",
	"delay_window_ms", "delay_falloff", "summon_c", "summon_for", "injury_every", "refuse_down_health",
	"soul_beta", "rho_min", "soul_cap", "soul_lockout", "curse_heal_taken_max", "curse_cost_raise_max",
	"curse_drain_raise_max", "c_comp_cap", "broken_threshold", "escape_realm_step", "escape_lock_penalty",
	"escape_min", "escape_max", "stops_cap_chaos", "stops_cap_soul", "sundered_res_pts", "exposed_res_all", "leaking_bill_up", "heavy_cost_up",
	"stagnation_dampen", "withering_heal_taken", "slackened_soul_res", "curse_slots", "slowed_cap",
	"pulse_ms", "time_limit_ms", "fatigue_start_ms", "cooldown_min_ms", "recharge_delay_ms",
	"soul_lockout_ms", "escape_channel_ms", "fight_hour_ms", "lost_last_keep_ms", "composed_after_ms",
	"pressing_after_ms", "act_window_ms",
]

## Standard combat tag vocabulary interned alongside damage types, elements, statuses, and request tags.
const STANDARD_TAGS: PackedStringArray = [
	"hit", "over_time", "curse", "ward", "art", "artifact", "talisman", "formation", "companion", "basic",
	"quick", "slow", "cheap", "costly", "sword", "palm", "seal", "beast", "song", "bow", "mist", "pierce",
	"lock", "poison", "cleanse", "escape", "bleed", "burn", "trigger", "return",
	"movement", "rekindled", "tick", "composed", "pressing", "field", "phu_bao", "heal", "buff", "debuff",
	"hoa", "thuy", "tho", "kim", "moc", "bang", "loi", "phong", "quang", "am",
	"saber", "spear", "feint", "forbidden", "demonic", "ghost", "undead", "creature",
	"domain", "landscape", "pill", "artifact_active",
]

## Scalar fields read from [FighterProfile] into the profile payload dictionary.
const P_SCALARS: PackedStringArray = [
	"realm", "m", "n_body", "n_qi", "crit", "crit_mult", "evade", "acc", "body_shield", "ward_pts",
	"ward_layer", "drain", "block", "body_pts", "body_block", "bs_mult", "regen_bonus", "hregen", "healing",
	"cost_red", "hp_pay", "gain_on_hit", "leech_qi", "leech_hp", "reserved", "stage_mult", "art_speed_pct",
	"basic_speed_pct", "opening_haste_pct", "ward_bill_pct", "cleanse_pulse", "cleanse_cost", "cleanse_share",
	"divine_sense", "soul_res", "x_soul", "tam_ma", "timer_resist", "basic_coef_add",
]

## Scalar fields read from [ArtDef] into each packed art entry.
const A_SCALARS: PackedStringArray = [
	"c", "cost", "cd", "m_mult", "charges", "heal", "qi_restore", "hp_cost", "bypass", "convert_share",
	"buff_n", "buff_dur", "debuff_n", "debuff_dur", "cleanse", "soul_pct", "soul_part", "escape",
	"node_speed_pct", "node_cost_pct",
]

## Complete canonical combat action verbs (assets/data/combat_engine.json ACTIONS + cull; Slice 5a).
const CANONICAL_VERBS := {
	"bank": true,
	"burn_life": true,
	"burn_pill": true,
	"burn_qi": true,
	"cleanse": true,
	"consume": true,
	"copy_foe_art": true,
	"counter": true,
	"cull": true,
	"decoy": true,
	"emit": true,
	"fire_art": true,
	"free_hit": true,
	"gain_qi": true,
	"ground_tag": true,
	"heal": true,
	"last_act": true,
	"last_act_window": true,
	"meter": true,
	"mod": true,
	"move_own_debuffs": true,
	"protect": true,
	"refresh": true,
	"refund": true,
	"refuse_down": true,
	"release_ward": true,
	"remove_art": true,
	"return_damage": true,
	"self_hit": true,
	"shield": true,
	"stacks": true,
	"state": true,
	"status": true,
	"stop_clock": true,
	"store_damage": true,
	"strip": true,
	"summon": true,
	"swap_loadout": true,
	"timer": true,
	"ward_grow": true,
}

## Complete canonical combat events (assets/data/combat_engine.json EVENTS; Slice 5a).
const CANONICAL_EVENTS := {
	"always": true,
	"art_fired": true,
	"batch_ended": true,
	"blocked": true,
	"broken": true,
	"buff_gained": true,
	"cleansed": true,
	"crit": true,
	"decoy_struck": true,
	"down": true,
	"empowered": true,
	"escape_failed": true,
	"evaded": true,
	"fight_start": true,
	"foe_art_fired": true,
	"foe_cost_extra": true,
	"foe_ward_paid": true,
	"heal_overflow": true,
	"heal_restored": true,
	"hit_landed": true,
	"hit_stopped": true,
	"kill": true,
	"overflow": true,
	"pill_burned": true,
	"pulse": true,
	"qi_drained": true,
	"refused": true,
	"shield_broken": true,
	"soul_hit": true,
	"soul_taken": true,
	"status_applied": true,
	"step_unlocked": true,
	"tick_dealt": true,
	"tick_taken": true,
	"ward_absorbed": true,
	"was_evaded": true,
	"was_hit": true,
	"wounded": true,
}

## Complete canonical combat readables (EffectDef.ReadDef.key from EffectCompiler._read; Slice 5a).
const CANONICAL_READABLES := {
	# No-side readables (side == 2)
	"time": true,
	"event": true,
	"tag": true,
	"cycle": true,
	# Side readables (EffectCompiler.SIDE_READS)
	"hp_share": true,
	"hp_missing_share": true,
	"qi_share": true,
	"qi_missing_share": true,
	"distinct_statuses": true,
	"fired": true,
	"curses": true,
	"cleansable": true,
	"ward_paid": true,
	"body_shield_share": true,
	"boss": true,
	"tam_ma": true,
	"state.any": true,
	"buff_elements": true,
	"evade": true,
	"since_hit": true,
	"hp_max_lead": true,
	"composed": true,
	"composed_time": true,
	"pressing": true,
	"foe_pressed": true,
	"since_act": true,
	"field_up": true,
	"broken": true,
	"wounded": true,
	"ward_share": true,
	"ward_peak": true,
	"ward_of_peak": true,
	"divine_sense_lead": true,
	# Parameterized side readables
	"tech_layer": true,
	"layer": true,
	"has_tag": true,
	"life": true,
	"buff": true,
	"debuff": true,
	"status": true,
	"counter": true,
	"state": true,
	"since": true,
	"step": true,
	"lost_last": true,
	"counter_hours": true,
	"counter_this_hour": true,
	"fired_within": true,
}

## Complete canonical combat mod stat keys (assets/data/combat_engine.json MOD_KEYS; Slice 5a).
const CANONICAL_MOD_KEYS := {
	"L1": true,
	"L2": true,
	"L3": true,
	"L4": true,
	"L5": true,
	"acc": true,
	"art_cost_hp": true,
	"art_speed": true,
	"basic_coef": true,
	"basic_speed": true,
	"block": true,
	"blood_cast": true,
	"bypass": true,
	"cast_ward_dur": true,
	"cleanse_resist": true,
	"companion_power": true,
	"companion_speed": true,
	"cost_red": true,
	"counted_crit": true,
	"counted_curse_per": true,
	"crit": true,
	"crit_cap_to": true,
	"crit_mult": true,
	"curse_effect": true,
	"curse_fast": true,
	"curse_reflect": true,
	"dampen_taken": true,
	"delay_immune": true,
	"dmg_more": true,
	"escape": true,
	"evade": true,
	"foe_soul_res": true,
	"gain_on_hit": true,
	"heal_cap": true,
	"heal_taken": true,
	"healing": true,
	"hp_cost_red": true,
	"hregen": true,
	"hregen_inc": true,
	"ignore_block": true,
	"leech_hp": true,
	"leech_qi": true,
	"lock": true,
	"next_art_cost": true,
	"no_block": true,
	"no_body_shield": true,
	"no_evade": true,
	"no_gain_on_hit": true,
	"no_regen": true,
	"opening_haste": true,
	"overheat": true,
	"pen": true,
	"pierce": true,
	"pill_double": true,
	"qi_on_crit": true,
	"reflect_first": true,
	"regen": true,
	"resist": true,
	"shield_hold": true,
	"shield_pays": true,
	"soul_reflect": true,
	"soul_res": true,
	"speed_locked": true,
	"stack_dur": true,
	"stack_grant": true,
	"stack_more": true,
	"status_chance": true,
	"status_chance_pct": true,
	"status_dur": true,
	"status_dur_stack": true,
	"status_immune": true,
	"status_resist": true,
	"sure_crit": true,
	"talisman_fast": true,
	"tick_block": true,
	"tick_to_heal": true,
	"timer_resist": true,
	"unmoved": true,
	"ward_bill": true,
	"ward_fixed": true,
	"ward_pct": true,
	"x_soul": true,
	"tick_evade": true,
	"double_block": true,
	"convert_least_resisted": true,
	"soul_lockout_per_art": true,
	"untargetable": true,
	"companion_sink": true,
	"body_stops_chaos": true,
	"body_stops_soul": true,
	"shield_floor": true,
	"shield_no_wear": true,
	"sweep_wards": true,
	"max_hit_hp_share": true,
	"ignore_dampen": true,
	"immune_foe_on_hit": true,
	"no_conditional_l5": true,
	"escape_instant": true,
	"escape_sure": true,
	"foe_layer_clip": true,
	"foe_no_refusal": true,
	"batch_grow": true,
	"batch_decay_flat": true,
	"batch_decay_share": true,
	"snap_cd_to_pulse": true,
	"cost_over_pulse": true,
	"leech_on_ticks": true,
}

## Non-stat filter/metadata keys allowed inside a "mod" action's arg dictionary.
const MOD_FILTER_KEYS := {
	"for": true,
	"stack": true,
	"dtype": true,
	"element": true,
	"tags": true,
	"kind": true,
	"status": true,
	"art_id": true,
	"not_tags": true,
	"not_art_id": true,
	"is_crit": true,
	"source": true,
	"group": true,
}

## Initial high-water thresholds for amortized O(1) dead-weakref cache pruning on cache miss.
const _CONSTANTS_PRUNE_THRESHOLD := 16
const _PROFILE_PRUNE_THRESHOLD := 128
const _LADDER_PRUNE_THRESHOLD := 16
const _LIBRARY_PRUNE_THRESHOLD := 16

## instance_id(CombatConstants) -> {"ref": WeakRef, "handle": RefCounted}
static var _constants_cache: Dictionary = {}
static var _constants_next_prune: int = _CONSTANTS_PRUNE_THRESHOLD
## instance_id(FighterProfile) -> {"ref": WeakRef, "k_ref": WeakRef, "k_id": int, "result": Dictionary}
static var _profile_cache: Dictionary = {}
static var _profile_next_prune: int = _PROFILE_PRUNE_THRESHOLD
## instance_id(RatingLadder) -> {"ref": WeakRef, "k_ref": WeakRef, "k_id": int, "handle": RefCounted}
static var _ladder_cache: Dictionary = {}
static var _ladder_next_prune: int = _LADDER_PRUNE_THRESHOLD
## instance_id(GameData) -> {"k_id": int, "lib": Dict, "eff": Dict, "sets": Dict, "eng": Dict, "diag": Dict, "handle": RefCounted}
## Uses instance_id + is_same validation with zero WeakRef objects (no leak on freed GameData).
static var _library_cache: Dictionary = {}
static var _library_next_prune: int = _LIBRARY_PRUNE_THRESHOLD
## Guards concurrent thread access to _constants_cache, _profile_cache, _ladder_cache, and _library_cache.
static var _cache_mutex: Mutex = Mutex.new()


## Packs [param k] into the Dictionary schema expected by [code]FightCore.pack_constants()[/code],
## including the sorted, deduplicated known tag vocabulary under [code]"tags"[/code].
static func constants_to_dict(k: CombatConstants) -> Dictionary:
	var d: Dictionary = {}
	if k == null:
		return d
	for key in K_SCALARS:
		d[key] = float(k.get(key))
	d["fire_log_ms"] = float(Fight.FIRE_LOG_MS)
	d["fatigue_by_realm"] = k.fatigue_by_realm
	var sleep_def: Dictionary = k.status.get("sleep", {}) if k.status.get("sleep") is Dictionary else {}
	var drunk_def: Dictionary = k.status.get("drunk", {}) if k.status.get("drunk") is Dictionary else {}
	d["sleep_wake_cut"] = float(sleep_def.get("wake_cut", 0.2))
	d["drunk_slow"] = float(drunk_def.get("slow", 0.08))
	d["drunk_acc_down"] = float(drunk_def.get("acc_down", 0.1))
	d["drunk_water_taken_at"] = float(drunk_def.get("water_taken_at", 3.0))
	d["drunk_water_taken"] = float(drunk_def.get("water_taken", 0.1))
	d["realm_def"] = k.realm_def
	d["u"] = k.u
	d["supp"] = k.supp
	d["block_unit"] = k.block_unit
	d["realm_lifespan"] = k.realm_lifespan
	d["layer_caps"] = k.layer_caps
	d["l1_soft"] = k.l1_soft
	d["body_as_l3_pts"] = k.body_as_l3_pts
	d["carried_ground_shares"] = k.carried_ground_shares
	d["prep_choices"] = _to_plain_variant(k.prep_choices)
	d["dtypes"] = PackedStringArray(CombatConstants.DTYPES)
	d["elements"] = PackedStringArray(CombatConstants.ELEMENTS)
	var req_tags := PackedStringArray()
	for rt in k.request_tags:
		var rts: String = str(rt)
		if rts != "" and not req_tags.has(rts):
			req_tags.append(rts)
	d["request_tags"] = req_tags
	d["tags"] = _collect_known_tags(k)
	d["buff"] = _to_plain_variant(k.buff)
	d["debuff"] = _to_plain_variant(k.debuff)
	d["tick_type"] = _to_plain_variant(k.tick_type)
	d["elem_type"] = _to_plain_variant(k.elem_type)
	d["status"] = _to_plain_variant(k.status)
	return d


## Packs [param p] into the Dictionary schema expected by [code]FightCore.pack_profile()[/code] (Slice 5a:
## complete Stage 5/6 world-depth vocabulary + M1 Talismans & Phu Bao), or returns [code]{"refused": reason}[/code]
## if [param p] is malformed or uses an unknown combat vocabulary token.
static func profile_to_dict(k: CombatConstants, p: FighterProfile) -> Dictionary:
	if k == null or p == null:
		return {"refused": "null constants or profile"}
	if p.effects.is_empty() and (not p.always_by_key.is_empty() or not p.listeners.is_empty()):
		return {"refused": "unindexed Effects"}

	var d: Dictionary = {}
	for key in P_SCALARS:
		d[key] = float(p.get(key))
	d["boss"] = p.boss
	d["diagram_always"] = p.diagram_always
	d["formation_standing"] = p.formation_standing
	d["base_lifespan"] = p.base_lifespan
	d["has_batch_ended_listener"] = p.listeners.has("batch_ended")
	d["refusals"] = p.refusals
	d["max_art_slots"] = p.max_art_slots

	# Prepared pill (world-depth Stage 5, smoke only): {} when absent, else {element, grade, fail}.
	var pill_out: Dictionary = {}
	if not p.pill.is_empty():
		var pel: String = str(p.pill.get("element", ""))
		if pel != "" and not CombatConstants.ELEMENT_SET.has(pel):
			return {"refused": "pill unknown element %s" % pel}
		pill_out = {
			"element": pel,
			"grade": int(p.pill.get("grade", 1)),
			"fail": float(p.pill.get("fail", 0.0)),
		}
	d["pill"] = pill_out

	# Kept counted chances {id: {start, p}} (world-depth Stage 5; Playing Past the Break).
	var meters_out: Dictionary = {}
	for raw_mid in p.meters:
		var mid: String = str(raw_mid)
		var raw_m: Variant = p.meters[raw_mid]
		if not (raw_m is Dictionary):
			return {"refused": "malformed meter %s" % mid}
		var md: Dictionary = raw_m as Dictionary
		meters_out[mid] = {
			"start": float(md.get("start", 0.0)),
			"p": float(md.get("p", 0.0)),
		}
	d["meters"] = meters_out

	# Technique layers {tech_id: int} (read as own.tech_layer.<id>).
	var tech_layers_out: Dictionary = {}
	for raw_tid in p.tech_layers:
		tech_layers_out[str(raw_tid)] = int(p.tech_layers[raw_tid])
	d["tech_layers"] = tech_layers_out

	# Fighter-level tags (Lane B3b: own/foe.has_tag.<tag>).
	var ftags_out: Array = []
	for ft in p.tags:
		var fts: String = str(ft)
		if fts != "":
			ftags_out.append(fts)
	d["tags"] = ftags_out

	# Extensible R13 life map {key: float} (Lane B3b: own/foe.life.<key>).
	var life_out: Dictionary = {}
	for lk in p.life:
		life_out[str(lk)] = float(p.life[lk])
	d["life"] = life_out

	# M1 Talismans (story-004): optional slotted Phu Bao treasure spec ({} when absent).
	var pb_out: Dictionary = _pack_phu_bao(k, p)
	if pb_out.has("refused"):
		return pb_out
	d["phu_bao"] = pb_out

	var feeds_arr: Array = []
	for raw_f in p.feeds:
		if raw_f is Array and (raw_f as Array).size() >= 3:
			var fa: Array = raw_f as Array
			var fi: int = int(fa[0])
			var tj: int = int(fa[1])
			var fms: int = int(fa[2])
			if fi < 0 or fi >= p.arts.size() or tj < 0 or tj >= p.arts.size():
				return {"refused": "feed slot out of range [%d -> %d]" % [fi, tj]}
			feeds_arr.append([fi, tj, fms])
		elif raw_f is PackedInt32Array and (raw_f as PackedInt32Array).size() >= 3:
			var fp: PackedInt32Array = raw_f as PackedInt32Array
			var fi2: int = int(fp[0])
			var tj2: int = int(fp[1])
			var fms2: int = int(fp[2])
			if fi2 < 0 or fi2 >= p.arts.size() or tj2 < 0 or tj2 >= p.arts.size():
				return {"refused": "feed slot out of range [%d -> %d]" % [fi2, tj2]}
			feeds_arr.append([fi2, tj2, fms2])
		else:
			return {"refused": "malformed feed entry"}
	d["feeds"] = feeds_arr

	var states_dict: Dictionary = {}
	for raw_sid in p.states:
		var sid: String = str(raw_sid)
		var raw_st: Variant = p.states[raw_sid]
		var st: Dictionary = raw_st if raw_st is Dictionary else {}
		var tags_out: Array = []
		var raw_tags: Variant = st.get("tags")
		if raw_tags is Array:
			for tg in (raw_tags as Array):
				var tgs: String = str(tg)
				if tgs != "":
					tags_out.append(tgs)
		elif raw_tags is PackedStringArray:
			for tg in (raw_tags as PackedStringArray):
				if tg != "":
					tags_out.append(tg)
		var mods_out: Dictionary = {}
		var raw_mods: Variant = st.get("mods")
		if raw_mods is Dictionary:
			for mk in (raw_mods as Dictionary):
				var mks: String = str(mk)
				if not CANONICAL_MOD_KEYS.has(mks):
					return {"refused": "state %s: mod key %s" % [sid, mks]}
				mods_out[mks] = float((raw_mods as Dictionary)[mk])
		var suppress_out: Array = []
		var raw_sup: Variant = st.get("suppress")
		if raw_sup is Array:
			for aid in (raw_sup as Array):
				suppress_out.append(str(aid))
		elif raw_sup is PackedStringArray:
			for aid in (raw_sup as PackedStringArray):
				suppress_out.append(str(aid))
		var ov_el: String = str(st.get("override_element", ""))
		if ov_el != "" and not CombatConstants.ELEMENT_SET.has(ov_el):
			return {"refused": "state %s: unknown override_element %s" % [sid, ov_el]}
		states_dict[sid] = {
			"mods": mods_out,
			"suppress": suppress_out,
			"tags": tags_out,
			"override_element": ov_el,
		}
	if p.state_start != "" and not states_dict.has(p.state_start):
		return {"refused": "unknown state_start %s" % p.state_start}
	d["states"] = states_dict
	d["state_start"] = p.state_start

	var cdef_dict: Dictionary = {}
	for cid in p.counter_def:
		var raw_c: Variant = p.counter_def[cid]
		var cd: Dictionary = raw_c if raw_c is Dictionary else {}
		var upkeep_out: Dictionary = {}
		var raw_up: Variant = cd.get("upkeep")
		if raw_up != null:
			if not (raw_up is Dictionary):
				return {"refused": "malformed counter upkeep on %s" % str(cid)}
			var upd: Dictionary = raw_up as Dictionary
			if not upd.is_empty():
				var up_pool: String = str(upd.get("pool", "qi"))
				if up_pool != "qi" and up_pool != "hp":
					return {"refused": "counter %s: unknown upkeep pool %s" % [str(cid), up_pool]}
				upkeep_out = {
					"pool": up_pool,
					"per_stack": float(upd.get("per_stack", 0.0)),
				}
		var cap_v: Variant = cd.get("cap")
		var has_cap: bool = cap_v != null
		var each_for_v: Variant = cd.get("each_for")
		var decay_v: Variant = cd.get("decay_per_pulse")
		var decay_share_v: Variant = cd.get("decay_share")
		cdef_dict[str(cid)] = {
			"cap": float(cap_v) if has_cap else -1.0,
			"has_cap": has_cap,
			"each_for": float(each_for_v) if each_for_v != null else 0.0,
			"decay_per_pulse": float(decay_v) if decay_v != null else 0.0,
			"decay_share": float(decay_share_v) if decay_share_v != null else 0.0,
			"growing": bool(cd.get("growing", false)),
			"upkeep": upkeep_out,
		}
	d["counter_def"] = cdef_dict

	var effects_arr: Array = []
	for e: EffectDef in p.effects:
		var eff_refusal: String = _validate_effect(k, e)
		if eff_refusal != "":
			return {"refused": "Effect %s: %s" % [e.id, eff_refusal]}
		var packed_conds: Array = []
		for c: EffectDef.CondDef in e.conds:
			packed_conds.append(_pack_cond(c))
		var packed_actions: Array = []
		for act: EffectDef.ActionDef in e.actions:
			packed_actions.append(_pack_action(act))
		effects_arr.append({
			"id": e.id,
			"on": e.on,
			"filter": _pack_filter(e.filter),
			"conds": packed_conds,
			"scale": _pack_scale(e.scale) if e.scale != null else {},
			"has_scale": e.scale != null,
			"per_fight": e.per_fight,
			"per_pulse": e.per_pulse,
			"cooldown": float(e.cooldown),
			"per_firing": e.per_firing,
			"scale_per_pulse": float(e.scale_per_pulse),
			"chance": float(e.chance),
			"held": e.held,
			"held_until": e.held_until,
			"held_cap": float(e.held_cap),
			"actions": packed_actions,
		})
	d["effects"] = effects_arr

	var resist: Dictionary = {}
	for key in p.resist:
		resist[str(key)] = float(p.resist[key])
	d["resist"] = resist
	d["layers"] = p.layers

	var els: Array = CombatConstants.ELEMENTS
	var sp := PackedFloat64Array()
	for kind in ["buff", "debuff"]:
		for el in els:
			sp.append(StackMath.stack_power(k, p, str(el), kind))
	d["stack_power"] = sp

	var has_sdur: bool = not p.stack_dur.is_empty()
	d["stack_dur_has"] = has_sdur
	var sdp := PackedFloat64Array()
	if has_sdur:
		for kind in ["buff", "debuff"]:
			for el in els:
				sdp.append(StackMath.stack_pct(p.stack_dur, str(el), kind))
	d["stack_dur_pct"] = sdp

	var alias: Dictionary = {}
	for key in p.stack_alias:
		var mapped: Array = []
		for target_el in (p.stack_alias[key] as Array):
			mapped.append(str(target_el))
		alias[str(key)] = mapped
	d["stack_alias"] = alias

	var shields: Array = []
	for s: WardShieldDef in p.shields:
		var stops: Dictionary = {}
		for key in s.stops:
			stops[str(key)] = float(s.stops[key])
		shields.append({
			"size": s.size,
			"standing": s.standing,
			"pieces": s.pieces,
			"floor_share": s.floor_share,
			"stops": stops,
		})
	d["shields"] = shields

	var wards: Array = []
	for w: ExtraWardDef in p.wards:
		var pay: Dictionary = {}
		for key in w.payload:
			pay[str(key)] = float(w.payload[key])
		wards.append({
			"model": int(w.model),
			"payload": pay,
			"block": w.block,
			"shield": w.shield,
			"cost": w.cost,
			"drain": w.drain,
			"cooldown": w.cooldown,
			"up": w.up,
			"evade": w.evade,
		})
	d["wards"] = wards

	var pack_art_full := func(a: ArtDef) -> Dictionary:
		var ad: Dictionary = _pack_art_base(k, a)
		if ad.has("refused"):
			return ad
		var steps_arr: Array = []
		for raw_sd in a.steps:
			if not (raw_sd is ArtOverride.StepDef):
				return {"refused": "malformed step on %s" % str(a.id)}
			var sd: ArtOverride.StepDef = raw_sd as ArtOverride.StepDef
			var step_conds: Array = []
			for sc: EffectDef.CondDef in sd.conds:
				var sc_refusal: String = _validate_cond(k, sc)
				if sc_refusal != "":
					return {"refused": "step cond on %s: %s" % [str(a.id), sc_refusal]}
				step_conds.append(_pack_cond(sc))
			var step_pay: Array = []
			for sp_act: EffectDef.ActionDef in sd.pay:
				var sp_refusal: String = _validate_action(k, sp_act)
				if sp_refusal != "":
					return {"refused": "step pay on %s: %s" % [str(a.id), sp_refusal]}
				step_pay.append(_pack_action(sp_act))
			var step_art: Dictionary = _pack_art_base(k, sd.art)
			if step_art.has("refused"):
				return {"refused": "step art on %s: %s" % [str(a.id), str(step_art["refused"])]}
			steps_arr.append({
				"conds": step_conds,
				"hp_cost": float(sd.hp_cost),
				"pay": step_pay,
				"pay_effect_id": sd.pay_effect.id if sd.pay_effect != null else (str(a.id) + "-step"),
				"art": step_art,
			})
		ad["steps"] = steps_arr

		var empower_arr: Array = []
		for raw_em in a.empower:
			if not (raw_em is ArtOverride.EmpowerDef):
				return {"refused": "malformed empower on %s" % str(a.id)}
			var em: ArtOverride.EmpowerDef = raw_em as ArtOverride.EmpowerDef
			var em_conds: Array = []
			for ec: EffectDef.CondDef in em.conds:
				var ec_refusal: String = _validate_cond(k, ec)
				if ec_refusal != "":
					return {"refused": "empower cond on %s: %s" % [str(a.id), ec_refusal]}
				em_conds.append(_pack_cond(ec))
			var em_pay: Array = []
			for ep_act: EffectDef.ActionDef in em.pay:
				var ep_refusal: String = _validate_action(k, ep_act)
				if ep_refusal != "":
					return {"refused": "empower pay on %s: %s" % [str(a.id), ep_refusal]}
				em_pay.append(_pack_action(ep_act))
			var packed_ov: Dictionary = _pack_art_override(k, em.ov)
			if packed_ov.has("refused"):
				return {"refused": "empower override on %s: %s" % [str(a.id), str(packed_ov["refused"])]}
			empower_arr.append({
				"conds": em_conds,
				"pay": em_pay,
				"pay_effect_id": em.pay_effect.id if em.pay_effect != null else (str(a.id) + "-empower"),
				"override": packed_ov,
			})
		ad["empower"] = empower_arr
		return ad

	var arts: Array = []
	for a: ArtDef in p.arts:
		var ad: Dictionary = pack_art_full.call(a)
		if ad.has("refused"):
			return ad
		arts.append(ad)
	d["arts"] = arts

	var alt_arts: Array = []
	for a: ArtDef in p.alt_arts:
		var ad: Dictionary = pack_art_full.call(a)
		if ad.has("refused"):
			return ad
		alt_arts.append(ad)
	d["alt_arts"] = alt_arts

	var comps: Array = []
	for c: FighterProfile.Companion in p.companions:
		var comp_tags: Array = []
		for ct in c.tags:
			var cts: String = str(ct)
			if cts != "":
				comp_tags.append(cts)
		comps.append({
			"c": c.c,
			"dtype": str(c.dtype),
			"cd": c.cd,
			"comp_id": str(c.comp_id),
			"tags": comp_tags,
		})
	d["companions"] = comps
	return d


## Normalizes a fight setup dictionary for the native boundary:
## [code]no_heal[/code] (bool, default false), [code]tags[/code] (PackedStringArray),
## [code]start_health_share[/code] (float, default 1.0), and [code]start_qi_share[/code] (float, default 1.0).
static func setup_to_dict(setup: Dictionary) -> Dictionary:
	var norm_tags := PackedStringArray()
	var raw_tags: Variant = setup.get("tags", [])
	if raw_tags is PackedStringArray:
		for t in (raw_tags as PackedStringArray):
			if t != "" and not norm_tags.has(t):
				norm_tags.append(t)
	elif raw_tags is Array:
		for t in (raw_tags as Array):
			var ts: String = str(t)
			if ts != "" and not norm_tags.has(ts):
				norm_tags.append(ts)
	return {
		"no_heal": bool(setup.get("no_heal", false)),
		"tags": norm_tags,
		"start_health_share": float(setup.get("start_health_share", 1.0)),
		"start_qi_share": float(setup.get("start_qi_share", 1.0)),
	}


## Packs [param k] through [param core] once per [CombatConstants] instance and caches the resulting
## native handle weakly by instance id. Returns [code]null[/code] if packing fails.
static func pack_constants_cached(core: Object, k: CombatConstants) -> RefCounted:
	if core == null or k == null or not k.errors.is_empty():
		return null
	var kid: int = k.get_instance_id()
	_cache_mutex.lock()
	var existing: Variant = _constants_cache.get(kid)
	if existing is Dictionary:
		var entry: Dictionary = existing
		var wr: WeakRef = entry.get("ref")
		if wr != null and wr.get_ref() == k:
			var cached_handle: RefCounted = entry.get("handle") as RefCounted
			_cache_mutex.unlock()
			return cached_handle
	_cache_mutex.unlock()

	var nk_var: Variant = core.call(&"pack_constants", constants_to_dict(k))
	if not (nk_var is RefCounted):
		push_error("NativeFightPack: FightCore.pack_constants returned non-RefCounted handle")
		return null
	var nk: RefCounted = nk_var as RefCounted
	var err: String = str(nk.call(&"get_error"))
	if err != "":
		push_error("NativeFightPack: pack_constants refused: %s" % err)
		return null

	_cache_mutex.lock()
	var recheck: Variant = _constants_cache.get(kid)
	if recheck is Dictionary:
		var re_entry: Dictionary = recheck
		var re_wr: WeakRef = re_entry.get("ref")
		if re_wr != null and re_wr.get_ref() == k:
			var existing_handle: RefCounted = re_entry.get("handle") as RefCounted
			_cache_mutex.unlock()
			return existing_handle
	if _constants_cache.size() >= _constants_next_prune:
		_prune_dict(_constants_cache)
		_constants_next_prune = maxi(_CONSTANTS_PRUNE_THRESHOLD, _constants_cache.size() * 2)
	_constants_cache[kid] = {"ref": weakref(k), "handle": nk}
	_cache_mutex.unlock()
	return nk


## Packs immutable [param p] against [param nk]/[param k] once per instance and caches the outcome weakly.
## Returns [code]{"ok": true, "handle": RefCounted}[/code] or [code]{"ok": false, "reason": String}[/code].
static func pack_profile_cached(core: Object, nk: RefCounted, k: CombatConstants, p: FighterProfile) -> Dictionary:
	if core == null or nk == null or k == null or p == null:
		return {"ok": false, "reason": "missing core, constants, or profile"}
	var pid: int = p.get_instance_id()
	var kid: int = nk.get_instance_id()
	_cache_mutex.lock()
	var existing: Variant = _profile_cache.get(pid)
	if existing is Dictionary:
		var entry: Dictionary = existing
		var wr: WeakRef = entry.get("ref")
		var kwr: WeakRef = entry.get("k_ref")
		if wr != null and wr.get_ref() == p and kwr != null and kwr.get_ref() == nk and int(entry.get("k_id", -1)) == kid:
			var cached_result: Dictionary = entry["result"] as Dictionary
			_cache_mutex.unlock()
			return cached_result
	_cache_mutex.unlock()

	var packed: Dictionary = profile_to_dict(k, p)
	var outcome: Dictionary
	if packed.has("refused"):
		outcome = {"ok": false, "reason": str(packed["refused"])}
	else:
		var np_var: Variant = core.call(&"pack_profile", nk, packed)
		if not (np_var is RefCounted):
			return {"ok": false, "reason": "FightCore.pack_profile returned non-RefCounted handle"}
		var np: RefCounted = np_var as RefCounted
		var err: String = str(np.call(&"get_error"))
		if err != "":
			outcome = {"ok": false, "reason": err}
		else:
			outcome = {"ok": true, "handle": np}

	_cache_mutex.lock()
	var recheck: Variant = _profile_cache.get(pid)
	if recheck is Dictionary:
		var re_entry: Dictionary = recheck
		var re_wr: WeakRef = re_entry.get("ref")
		var re_kwr: WeakRef = re_entry.get("k_ref")
		if re_wr != null and re_wr.get_ref() == p and re_kwr != null and re_kwr.get_ref() == nk and int(re_entry.get("k_id", -1)) == kid:
			var existing_result: Dictionary = re_entry["result"] as Dictionary
			_cache_mutex.unlock()
			return existing_result
	if _profile_cache.size() >= _profile_next_prune:
		_prune_dict(_profile_cache)
		_profile_next_prune = maxi(_PROFILE_PRUNE_THRESHOLD, _profile_cache.size() * 2)
	_profile_cache[pid] = {"ref": weakref(p), "k_ref": weakref(nk), "k_id": kid, "result": outcome}
	_cache_mutex.unlock()
	return outcome


## Packs [param ladder] through [param core] once per ([RatingLadder], [code]NativeConstants[/code]) pair and caches
## the resulting [code]NativeLadder[/code] handle weakly. Only packs the realm-typical [code]k = 0[/code] profiles;
## C++ scales all [code]k_max - k_min + 1[/code] rungs per realm directly. Returns [code]null[/code] on failure.
static func pack_ladder_cached(core: Object, nk: RefCounted, k: CombatConstants, ladder: RatingLadder) -> RefCounted:
	if core == null or nk == null or k == null or ladder == null or not ladder.errors.is_empty():
		return null
	var lid: int = ladder.get_instance_id()
	var kid: int = nk.get_instance_id()
	_cache_mutex.lock()
	var existing: Variant = _ladder_cache.get(lid)
	if existing is Dictionary:
		var entry: Dictionary = existing
		var wr: WeakRef = entry.get("ref")
		var kwr: WeakRef = entry.get("k_ref")
		if wr != null and wr.get_ref() == ladder and kwr != null and kwr.get_ref() == nk and int(entry.get("k_id", -1)) == kid:
			var cached_handle: RefCounted = entry.get("handle") as RefCounted
			_cache_mutex.unlock()
			return cached_handle
	_cache_mutex.unlock()

	var n_realms: int = ladder.realm_count()
	if n_realms <= 0 or ladder.typical_count() < n_realms:
		push_error("NativeFightPack: pack_ladder_cached requires populated ladders and typical profiles")
		return null

	var typical_handles: Array = []
	typical_handles.resize(n_realms)
	var ladders_arr: Array = []
	ladders_arr.resize(n_realms)
	for r in n_realms:
		var base_p: FighterProfile = ladder.rung_profile(r, 0)
		if base_p == null:
			push_error("NativeFightPack: pack_ladder_cached failed to load typical profile for realm %d" % r)
			return null
		var packed_p: Dictionary = pack_profile_cached(core, nk, k, base_p)
		if not bool(packed_p.get("ok", false)):
			push_error("NativeFightPack: pack_ladder_cached refused typical profile realm %d: %s" % [r, str(packed_p.get("reason", "unknown"))])
			return null
		typical_handles[r] = packed_p["handle"]
		ladders_arr[r] = ladder.ladder(r)

	var nl_var: Variant = core.call(&"pack_ladder", nk, typical_handles, ladders_arr, ladder.k_max, ladder.rung_div, ladder.k_min)
	if not (nl_var is RefCounted):
		push_error("NativeFightPack: FightCore.pack_ladder returned non-RefCounted handle")
		return null
	var nl: RefCounted = nl_var as RefCounted
	var err: String = str(nl.call(&"get_error"))
	if err != "":
		push_error("NativeFightPack: pack_ladder refused: %s" % err)
		return null

	_cache_mutex.lock()
	var recheck: Variant = _ladder_cache.get(lid)
	if recheck is Dictionary:
		var re_entry: Dictionary = recheck
		var re_wr: WeakRef = re_entry.get("ref")
		var re_kwr: WeakRef = re_entry.get("k_ref")
		if re_wr != null and re_wr.get_ref() == ladder and re_kwr != null and re_kwr.get_ref() == nk and int(re_entry.get("k_id", -1)) == kid:
			var existing_handle: RefCounted = re_entry.get("handle") as RefCounted
			_cache_mutex.unlock()
			return existing_handle
	if _ladder_cache.size() >= _ladder_next_prune:
		_prune_dict(_ladder_cache)
		_ladder_next_prune = maxi(_LADDER_PRUNE_THRESHOLD, _ladder_cache.size() * 2)
	_ladder_cache[lid] = {"ref": weakref(ladder), "k_ref": weakref(nk), "k_id": kid, "handle": nl}
	_cache_mutex.unlock()
	return nl


## Returns true when [param v] is a native [code]NativeProfile[/code] GDExtension handle (ADR-0015 Decision 7:
## uses [method Object.get_class] without naming any GDExtension class as a GDScript type identifier).
static func is_native_profile(v: Variant) -> bool:
	return v is Object and (v as Object).get_class() == "NativeProfile"


## Packs the combat library ([code]combat_library[/code], [code]combat_effects[/code], [code]items_sets[/code],
## [code]combat_engine[/code], and [code]crafting_diagrams[/code] node cost bound) once per [GameData] instance
## into an immutable [code]NativeLibrary[/code] handle. Validated by [method is_same] on all source dictionaries
## and instance id (zero [WeakRef] allocations). Returns [code]null[/code] on failure.
static func pack_library_cached(core: Object, nk: RefCounted, gd: GameData) -> RefCounted:
	if core == null or nk == null or gd == null:
		return null
	var lib_d: Dictionary = gd.file("combat_library")
	var eff_d: Dictionary = gd.file("combat_effects")
	var sets_d: Dictionary = gd.file("items_sets")
	var eng_d: Dictionary = gd.file("combat_engine")
	var diag_d: Dictionary = gd.file("crafting_diagrams") if (gd.registry != null and gd.registry.has_file("crafting_diagrams")) else {}
	var gid: int = gd.get_instance_id()
	var kid: int = nk.get_instance_id()

	_cache_mutex.lock()
	var existing: Variant = _library_cache.get(gid)
	if existing is Dictionary:
		var entry: Dictionary = existing as Dictionary
		if is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd) \
				and int(entry.get("k_id", -1)) == kid and is_instance_id_valid(kid) and is_same(instance_from_id(kid), nk) \
				and is_same(entry.get("lib", null), lib_d) and is_same(entry.get("eff", null), eff_d) \
				and is_same(entry.get("sets", null), sets_d) and is_same(entry.get("eng", null), eng_d) \
				and is_same(entry.get("diag", null), diag_d):
			var cached_handle: RefCounted = entry.get("handle") as RefCounted
			_cache_mutex.unlock()
			return cached_handle
	_cache_mutex.unlock()

	var payload := {
		"combat_library": lib_d,
		"combat_effects": eff_d,
		"items_sets": sets_d,
		"combat_engine": eng_d,
		"node_cost_min_pct": float(diag_d.get("node_cost_min_pct", -50.0)),
	}
	var nlib_var: Variant = core.call(&"pack_library", nk, payload)
	if not (nlib_var is RefCounted):
		push_error("NativeFightPack: FightCore.pack_library returned non-RefCounted handle")
		return null
	var nlib: RefCounted = nlib_var as RefCounted
	var err: String = str(nlib.call(&"get_error"))
	if err != "":
		push_error("NativeFightPack: pack_library refused: %s" % err)
		return null

	_cache_mutex.lock()
	var recheck: Variant = _library_cache.get(gid)
	if recheck is Dictionary:
		var re_entry: Dictionary = recheck as Dictionary
		if is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd) \
				and int(re_entry.get("k_id", -1)) == kid and is_instance_id_valid(kid) and is_same(instance_from_id(kid), nk) \
				and is_same(re_entry.get("lib", null), lib_d) and is_same(re_entry.get("eff", null), eff_d) \
				and is_same(re_entry.get("sets", null), sets_d) and is_same(re_entry.get("eng", null), eng_d) \
				and is_same(re_entry.get("diag", null), diag_d):
			var existing_handle: RefCounted = re_entry.get("handle") as RefCounted
			_cache_mutex.unlock()
			return existing_handle
	if _library_cache.size() >= _library_next_prune:
		_prune_library_cache()
		_library_next_prune = maxi(_LIBRARY_PRUNE_THRESHOLD, _library_cache.size() * 2)
	_library_cache[gid] = {
		"k_id": kid,
		"lib": lib_d,
		"eff": eff_d,
		"sets": sets_d,
		"eng": eng_d,
		"diag": diag_d,
		"handle": nlib,
	}
	_cache_mutex.unlock()
	return nlib


## Compiles a compact [param build_file] directly into an immutable [code]NativeProfile[/code] handle via C++,
## returning [code]{"ok": true, "handle": RefCounted}[/code] or [code]{"ok": false, "reason": String}[/code].
static func compile_build_file_strict(core: Object, nk: RefCounted, gd: GameData, build_file: Dictionary) -> Dictionary:
	if core == null or nk == null or gd == null:
		return {"ok": false, "reason": "missing core, constants, or GameData"}
	var nlib: RefCounted = pack_library_cached(core, nk, gd)
	if nlib == null:
		return {"ok": false, "reason": "pack_library failed"}
	var np_var: Variant = core.call(&"compile_build_file", nk, nlib, build_file)
	if not (np_var is RefCounted):
		return {"ok": false, "reason": "FightCore.compile_build_file returned non-RefCounted handle"}
	var np: RefCounted = np_var as RefCounted
	var err: String = str(np.call(&"get_error"))
	if err != "":
		return {"ok": false, "reason": err}
	return {"ok": true, "handle": np}


## Compiles a compact [param build_file] directly into an immutable [code]NativeProfile[/code] handle via C++.
## Logs an error and returns [code]null[/code] if compilation fails.
static func compile_build_file(core: Object, nk: RefCounted, gd: GameData, build_file: Dictionary) -> RefCounted:
	var res: Dictionary = compile_build_file_strict(core, nk, gd, build_file)
	if bool(res.get("ok", false)):
		return res["handle"] as RefCounted
	push_error("NativeFightPack: compile_build_file refused: %s" % str(res.get("reason", "unknown")))
	return null


## Drops entries whose target object has been freed from all weak caches.
static func prune_caches() -> void:
	_cache_mutex.lock()
	_prune_dict(_constants_cache)
	_prune_dict(_profile_cache)
	_prune_dict(_ladder_cache)
	_prune_library_cache()
	_constants_next_prune = maxi(_CONSTANTS_PRUNE_THRESHOLD, _constants_cache.size() * 2)
	_profile_next_prune = maxi(_PROFILE_PRUNE_THRESHOLD, _profile_cache.size() * 2)
	_ladder_next_prune = maxi(_LADDER_PRUNE_THRESHOLD, _ladder_cache.size() * 2)
	_library_next_prune = maxi(_LIBRARY_PRUNE_THRESHOLD, _library_cache.size() * 2)
	_cache_mutex.unlock()


## Clears all weak caches (for tests and leak checks).
static func clear_caches() -> void:
	_cache_mutex.lock()
	_constants_cache.clear()
	_profile_cache.clear()
	_ladder_cache.clear()
	_library_cache.clear()
	_constants_next_prune = _CONSTANTS_PRUNE_THRESHOLD
	_profile_next_prune = _PROFILE_PRUNE_THRESHOLD
	_ladder_next_prune = _LADDER_PRUNE_THRESHOLD
	_library_next_prune = _LIBRARY_PRUNE_THRESHOLD
	_cache_mutex.unlock()


static func _collect_known_tags(k: CombatConstants) -> PackedStringArray:
	var seen: Dictionary = {}
	for dt in CombatConstants.DTYPES:
		var s: String = str(dt)
		if s != "":
			seen[s] = true
	for el in CombatConstants.ELEMENTS:
		var s: String = str(el)
		if s != "":
			seen[s] = true
	for sid in k.status.keys():
		var s: String = str(sid)
		if s != "":
			seen[s] = true
		var sdef: Variant = k.status[sid]
		if sdef is Dictionary:
			var st_tags: Variant = (sdef as Dictionary).get("tags")
			if st_tags is Array:
				for stg in (st_tags as Array):
					var stgs: String = str(stg)
					if stgs != "":
						seen[stgs] = true
			if (sdef as Dictionary).get("tag") != null:
				var stg1: String = str((sdef as Dictionary).get("tag"))
				if stg1 != "":
					seen[stg1] = true
	for rt in k.request_tags:
		var s: String = str(rt)
		if s != "":
			seen[s] = true
	for std_tag in STANDARD_TAGS:
		if std_tag != "":
			seen[std_tag] = true
	var sorted_tags: Array = seen.keys()
	sorted_tags.sort()
	var out := PackedStringArray()
	out.resize(sorted_tags.size())
	for i in sorted_tags.size():
		out[i] = str(sorted_tags[i])
	return out


static func _prune_dict(cache: Dictionary) -> void:
	var dead: Array = []
	for key in cache.keys():
		var entry: Dictionary = cache[key]
		var wr: WeakRef = entry.get("ref")
		var kwr: WeakRef = entry.get("k_ref")
		if wr == null or wr.get_ref() == null or (kwr != null and kwr.get_ref() == null):
			dead.append(key)
	for key in dead:
		cache.erase(key)


static func _prune_library_cache() -> void:
	var dead: Array = []
	for key in _library_cache.keys():
		var gid: int = int(key)
		var entry: Dictionary = _library_cache[key] as Dictionary
		var kid: int = int(entry.get("k_id", -1))
		if not is_instance_id_valid(gid) or not is_instance_id_valid(kid):
			dead.append(key)
	for key in dead:
		_library_cache.erase(key)


static func _pack_read(r: EffectDef.ReadDef) -> Dictionary:
	return {
		"side": r.side,
		"key": r.key,
		"param": r.param,
		"window_ms": r.window_ms,
		"what": r.what,
	}


static func _pack_cond(c: EffectDef.CondDef) -> Dictionary:
	var any_arr: Array = []
	for sub in c.any:
		if sub is EffectDef.CondDef:
			any_arr.append(_pack_cond(sub as EffectDef.CondDef))
	return {
		"is_any": c.is_any,
		"any": any_arr,
		"read": _pack_read(c.read) if c.read != null else {},
		"op": c.op,
		"value": float(c.value),
	}


static func _pack_scale(sc: EffectDef.ScaleDef) -> Dictionary:
	return {
		"read": _pack_read(sc.read) if sc.read != null else {},
		"per": float(sc.per),
		"do_floor": sc.do_floor,
		"has_cap": sc.has_cap,
		"cap": float(sc.cap),
	}


static func _pack_action(act: EffectDef.ActionDef) -> Dictionary:
	var then_arr: Array = []
	for sub in act.then:
		if sub is EffectDef.ActionDef:
			then_arr.append(_pack_action(sub as EffectDef.ActionDef))
	var otherwise_arr: Array = []
	for sub in act.otherwise:
		if sub is EffectDef.ActionDef:
			otherwise_arr.append(_pack_action(sub as EffectDef.ActionDef))
	return {
		"verb": act.verb,
		"arg": _to_plain_variant(act.arg),
		"then": then_arr,
		"otherwise": otherwise_arr,
	}


static func _pack_filter(filt: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in filt:
		out[str(key)] = _to_plain_variant(filt[key])
	return out


static func _to_plain_variant(v: Variant) -> Variant:
	match typeof(v):
		TYPE_STRING_NAME:
			return str(v)
		TYPE_DICTIONARY:
			var out_d: Dictionary = {}
			var src_d: Dictionary = v as Dictionary
			for key in src_d:
				out_d[str(key)] = _to_plain_variant(src_d[key])
			return out_d
		TYPE_ARRAY:
			var out_a: Array = []
			for item in (v as Array):
				out_a.append(_to_plain_variant(item))
			return out_a
		TYPE_PACKED_STRING_ARRAY:
			var out_sa: Array = []
			for s in (v as PackedStringArray):
				out_sa.append(s)
			return out_sa
		_:
			return v


static func _pack_phu_bao(k: CombatConstants, p: FighterProfile) -> Dictionary:
	if p.phu_bao.is_empty():
		return {}
	var pb: Dictionary = p.phu_bao
	var pb_id: String = str(pb.get("id", "phu_bao"))
	var pb_tier: int = int(pb.get("tier", 2))
	var max_r: int = k.max_realm()
	if pb_tier < 0 or (max_r >= 0 and pb_tier > max_r):
		return {"refused": "phu_bao %s: tier %d out of range" % [pb_id, pb_tier]}
	var pb_dtype: String = str(pb.get("dtype", "phys"))
	if not (pb_dtype in CombatConstants.DTYPES):
		return {"refused": "phu_bao %s: unknown dtype %s" % [pb_id, pb_dtype]}
	var pb_elem: String = str(pb.get("element", ""))
	if not CombatConstants.ELEMENT_SET.has(pb_elem):
		return {"refused": "phu_bao %s: unknown element %s" % [pb_id, pb_elem]}

	var parts_out: Array = []
	var raw_parts: Variant = pb.get("parts")
	if raw_parts is Array and not (raw_parts as Array).is_empty():
		for raw_pt in (raw_parts as Array):
			if not (raw_pt is Array) or (raw_pt as Array).size() < 3:
				return {"refused": "phu_bao %s: malformed parts entry" % pb_id}
			var pt: Array = raw_pt as Array
			var p_dt: String = str(pt[1])
			var p_el: String = str(pt[2])
			if not (p_dt in CombatConstants.DTYPES):
				return {"refused": "phu_bao %s: part unknown dtype %s" % [pb_id, p_dt]}
			if not CombatConstants.ELEMENT_SET.has(p_el):
				return {"refused": "phu_bao %s: part unknown element %s" % [pb_id, p_el]}
			parts_out.append([float(pt[0]), p_dt, p_el])
	else:
		parts_out.append([1.0, pb_dtype, pb_elem])

	var tags_out: Array = []
	var raw_tags: Variant = pb.get("tags", ["talisman", "hit"])
	if raw_tags is Array:
		for tg in (raw_tags as Array):
			var tgs: String = str(tg)
			if tgs != "":
				tags_out.append(tgs)
	elif raw_tags is PackedStringArray:
		for tg in (raw_tags as PackedStringArray):
			if tg != "":
				tags_out.append(tg)

	var raw_guards: Variant = pb.get("guards", [])
	if p.phu_bao_guards.is_empty() and raw_guards is Array and not (raw_guards as Array).is_empty():
		return {"refused": "phu_bao %s: uncompiled guards" % pb_id}
	var guards_out: Array = []
	for g: EffectDef.CondDef in p.phu_bao_guards:
		var g_refusal: String = _validate_cond(k, g)
		if g_refusal != "":
			return {"refused": "phu_bao %s guard: %s" % [pb_id, g_refusal]}
		guards_out.append(_pack_cond(g))

	var raw_gate: Variant = pb.get("gate_conds", [])
	if p.phu_bao_gate_conds.is_empty() and raw_gate is Array and not (raw_gate as Array).is_empty():
		return {"refused": "phu_bao %s: uncompiled gate_conds" % pb_id}
	var gate_out: Array = []
	for gc: EffectDef.CondDef in p.phu_bao_gate_conds:
		var gc_refusal: String = _validate_cond(k, gc)
		if gc_refusal != "":
			return {"refused": "phu_bao %s gate_conds: %s" % [pb_id, gc_refusal]}
		gate_out.append(_pack_cond(gc))

	var ready_cd: float = float(pb.get("ready_cd", 2.5))
	return {
		"id": pb_id,
		"tier": pb_tier,
		"c_pb": float(pb.get("c_pb", 3.0)),
		"M_pb": float(pb.get("M_pb", 45.0)),
		"dtype": pb_dtype,
		"element": pb_elem,
		"parts": parts_out,
		"tags": tags_out,
		"armed": bool(pb.get("armed", false)),
		"unarmed_reason": str(pb.get("unarmed_reason", "Safety Latch SAFE")),
		"ready_cd": ready_cd,
		"ready_cd_ms": int(pb.get("ready_cd_ms", CombatConstants.ms(ready_cd))),
		"windup_ms": int(pb.get("windup_ms", 0)),
		"qi_share": float(pb.get("qi_share", 0.0)),
		"blood_ratio": float(pb.get("blood_ratio", 0.50)),
		"uses_per_fight": int(pb.get("uses_per_fight", 1)),
		"neg_dmg_mult": float(pb.get("neg_dmg_mult", 1.0)),
		"in_formation": bool(pb.get("in_formation", false)),
		"guards": guards_out,
		"gate_conds": gate_out,
	}


static func _pack_status_spec(k: CombatConstants, spec: StatusSpec) -> Dictionary:
	if spec == null:
		return {"refused": "null StatusSpec"}
	if spec.id != "internal_injury" and not k.status.has(spec.id):
		return {"refused": "unknown status %s" % spec.id}
	var extra: Dictionary = {}
	for key in spec.extra:
		extra[str(key)] = _to_plain_variant(spec.extra[key])
	return {
		"id": spec.id,
		"stacks": spec.stacks,
		"chance": spec.chance,
		"extra": extra,
	}


static func _pack_art_base(k: CombatConstants, a: ArtDef) -> Dictionary:
	if a == null:
		return {"refused": "null ArtDef"}
	var max_r: int = k.max_realm()
	if a.talisman_tier < -1 or (max_r >= 0 and a.talisman_tier > max_r):
		return {"refused": "talisman_tier %d out of range on %s" % [a.talisman_tier, str(a.id)]}
	var guards_arr: Array = []
	for g: EffectDef.CondDef in a.guards:
		var g_refusal: String = _validate_cond(k, g)
		if g_refusal != "":
			return {"refused": "guard on %s: %s" % [str(a.id), g_refusal]}
		guards_arr.append(_pack_cond(g))
	var movements_arr: Array = []
	for raw_mv in a.movements:
		if not (raw_mv is Dictionary):
			return {"refused": "malformed movement on %s" % str(a.id)}
		var mv: Dictionary = raw_mv as Dictionary
		var mv_actions: Array = []
		var raw_do: Variant = mv.get("do", [])
		if raw_do is Array:
			for raw_act in (raw_do as Array):
				if not (raw_act is EffectDef.ActionDef):
					return {"refused": "malformed movement action on %s" % str(a.id)}
				var act_def: EffectDef.ActionDef = raw_act as EffectDef.ActionDef
				var act_refusal: String = _validate_action(k, act_def)
				if act_refusal != "":
					return {"refused": "movement action on %s: %s" % [str(a.id), act_refusal]}
				mv_actions.append(_pack_action(act_def))
		var mv_e: Variant = mv.get("e")
		var mv_eid: String = (mv_e as EffectDef).id if mv_e is EffectDef else (str(a.id) + "-movement")
		movements_arr.append({
			"n": int(mv.get("n", 0)),
			"do": mv_actions,
			"effect_id": mv_eid,
		})
	var ad: Dictionary = {
		"id": str(a.id),
		"element": str(a.element),
		"dtype": str(a.dtype),
		"convert_to": str(a.convert_to),
		"split": a.split,
		"pool": str(a.pool),
		"group": a.group,
		"guards": guards_arr,
		"movement_counter": a.movement_counter,
		"movements": movements_arr,
		"is_talisman": a.is_talisman,
		"talisman_tier": a.talisman_tier,
		"talisman_stock": a.talisman_stock,
		"talisman_ward_s": float(a.talisman_ward_s),
		"talisman_ward_dur": float(a.talisman_ward_dur),
		"talisman_cleanse_share": float(a.talisman_cleanse_share),
		"talisman_cleanse_curses": a.talisman_cleanse_curses,
		"talisman_template": a.talisman_template,
		"talisman_free_slot": a.talisman_free_slot,
		"talisman_cost_cd_mult": float(a.talisman_cost_cd_mult),
		"free_slot_kind": a.free_slot_kind,
	}
	for key in A_SCALARS:
		ad[key] = float(a.get(key))
	var art_tags: Array = []
	for tg in a.tags:
		art_tags.append(str(tg))
	ad["tags"] = art_tags
	var sts: Array = []
	for spec: StatusSpec in a.statuses:
		var packed_st: Dictionary = _pack_status_spec(k, spec)
		if packed_st.has("refused"):
			return {"refused": "%s on %s" % [str(packed_st["refused"]), str(a.id)]}
		sts.append(packed_st)
	ad["statuses"] = sts
	return ad


static func _pack_art_override(k: CombatConstants, ov: ArtOverride) -> Dictionary:
	if ov == null:
		return {"refused": "null ArtOverride"}
	var keys_arr: Array = []
	var fields_dict: Dictionary = {}
	for raw_k in ov.keys:
		var ks: String = str(raw_k)
		if not ArtOverride.FIELDS.has(ks):
			return {"refused": "unknown ArtOverride field %s" % ks}
		keys_arr.append(ks)
		var v: Variant = ov.values.get(raw_k, ov.values.get(ks))
		match str(ArtOverride.FIELDS[ks]):
			"c", "bypass", "heal", "qi_restore", "soul_part":
				fields_dict[ks] = float(v)
			"cleanse":
				fields_dict[ks] = int(v)
			"dtype":
				fields_dict[ks] = str(v)
			"split":
				var sp_out := PackedFloat64Array()
				if v is PackedFloat64Array:
					sp_out = (v as PackedFloat64Array).duplicate()
				elif v is Array:
					for item in (v as Array):
						sp_out.append(float(item))
				fields_dict[ks] = sp_out
			"buff", "debuff":
				var arr_v: Array = v as Array if v is Array else []
				var bn: float = float(arr_v[0]) if arr_v.size() > 0 else 0.0
				var bdur: float = -1.0 if (arr_v.size() < 2 or arr_v[1] == null) else float(arr_v[1])
				fields_dict[ks] = [bn, bdur]
			"convert":
				var conv: Dictionary = v as Dictionary if v is Dictionary else {}
				var cshare: float = float(conv.get("share", 0.0))
				var cto: String = str(conv.get("to", "")) if cshare != 0.0 else ""
				fields_dict[ks] = {"to": cto, "share": cshare}
			"tags":
				var tags_out: Array = []
				if v is Array:
					for tg in (v as Array):
						tags_out.append(str(tg))
				elif v is PackedStringArray:
					for tg in (v as PackedStringArray):
						tags_out.append(tg)
				fields_dict[ks] = tags_out
			"statuses":
				var sts_out: Array = []
				if v is Array:
					for item in (v as Array):
						if not (item is StatusSpec):
							return {"refused": "non-StatusSpec in override statuses"}
						var packed_st: Dictionary = _pack_status_spec(k, item as StatusSpec)
						if packed_st.has("refused"):
							return packed_st
						sts_out.append(packed_st)
				fields_dict[ks] = sts_out
			_:
				return {"refused": "unsupported ArtOverride field %s" % ks}

	var add_sts: Array = []
	for spec: StatusSpec in ov.add_statuses:
		var packed_add: Dictionary = _pack_status_spec(k, spec)
		if packed_add.has("refused"):
			return packed_add
		add_sts.append(packed_add)

	return {
		"keys": keys_arr,
		"fields": fields_dict,
		"c_mult": float(ov.c_mult),
		"has_c_mult": ov.has_c_mult,
		"add_statuses": add_sts,
	}


static func _validate_effect(k: CombatConstants, e: EffectDef) -> String:
	if e == null:
		return "null EffectDef"
	if not CANONICAL_EVENTS.has(e.on):
		return "event %s" % e.on
	if e.held:
		if not CANONICAL_EVENTS.has(e.held_until) or e.held_until == "always":
			return "held_until %s" % e.held_until
	for c: EffectDef.CondDef in e.conds:
		var cr: String = _validate_cond(k, c)
		if cr != "":
			return cr
	if e.scale != null:
		var sr: String = _validate_read(k, e.scale.read)
		if sr != "":
			return sr
	for act: EffectDef.ActionDef in e.actions:
		var ar: String = _validate_action(k, act)
		if ar != "":
			return ar
	return ""


static func _validate_read(k: CombatConstants, r: EffectDef.ReadDef) -> String:
	if r == null:
		return "null ReadDef"
	if not CANONICAL_READABLES.has(r.key):
		return "readable %s" % r.key
	if r.key == "status" and r.param != "internal_injury" and not k.status.has(r.param):
		return "unknown status read %s" % r.param
	if (r.key == "buff" or r.key == "debuff") and (r.param == "" or not CombatConstants.ELEMENT_SET.has(r.param)):
		return "unknown element read %s.%s" % [r.key, r.param]
	if r.key == "layer" and not (r.param in ["L1", "L2", "L3", "L4", "L5"]):
		return "unknown layer read %s" % r.param
	if (r.key == "has_tag" or r.key == "life") and r.param == "":
		return "missing param for %s" % r.key
	return ""


static func _validate_cond(k: CombatConstants, c: EffectDef.CondDef) -> String:
	if c == null:
		return "null CondDef"
	if c.is_any:
		for sub in c.any:
			if sub is EffectDef.CondDef:
				var sr: String = _validate_cond(k, sub as EffectDef.CondDef)
				if sr != "":
					return sr
		return ""
	return _validate_read(k, c.read)


static func _validate_action(k: CombatConstants, act: EffectDef.ActionDef) -> String:
	if act == null:
		return "null ActionDef"
	if not CANONICAL_VERBS.has(act.verb):
		return "verb %s" % act.verb
	if act.arg is Dictionary:
		var arg: Dictionary = act.arg as Dictionary
		match act.verb:
			"mod":
				for key in arg:
					var ks: String = str(key)
					if not CANONICAL_MOD_KEYS.has(ks) and not MOD_FILTER_KEYS.has(ks):
						return "mod key %s" % ks
			"counter":
				var side_s: String = str(arg.get("side", "own"))
				if side_s != "" and side_s != "own" and side_s != "foe":
					return "counter side %s" % side_s
			"free_hit":
				var fh_dt: String = str(arg.get("dtype", "phys"))
				if fh_dt != "same" and not (fh_dt in CombatConstants.DTYPES):
					return "free_hit dtype %s" % fh_dt
			"self_hit", "return_damage", "last_act", "summon":
				var dt_s: String = str(arg.get("dtype", "phys"))
				if not (dt_s in CombatConstants.DTYPES):
					return "%s dtype %s" % [act.verb, dt_s]
			"release_ward":
				var rw_dt: String = str(arg.get("dtype", "cold"))
				if not (rw_dt in CombatConstants.DTYPES):
					return "release_ward dtype %s" % rw_dt
			"last_act_window":
				var raw_hits: Variant = arg.get("hits")
				if raw_hits is Array:
					for raw_h in (raw_hits as Array):
						if raw_h is Dictionary:
							var h_dt: String = str((raw_h as Dictionary).get("dtype", "phys"))
							if not (h_dt in CombatConstants.DTYPES):
								return "last_act_window dtype %s" % h_dt
			"fire_art":
				var fa_filt: Variant = arg.get("filter")
				if fa_filt is Dictionary and (fa_filt as Dictionary).has("element") and (fa_filt as Dictionary)["element"] != null:
					var fa_el: String = str((fa_filt as Dictionary)["element"])
					if not CombatConstants.ELEMENT_SET.has(fa_el):
						return "fire_art filter element %s" % fa_el
			"stacks":
				var st_el: String = str(arg.get("el", ""))
				if not CombatConstants.ELEMENT_SET.has(st_el):
					return "stacks element %s" % st_el
			"status":
				var sid: String = str(arg.get("id", ""))
				if sid != "internal_injury" and not k.status.has(sid):
					return "unknown status %s" % sid
				if arg.get("dtype") != null and str(arg.get("dtype")) != "" and not (str(arg.get("dtype")) in CombatConstants.DTYPES):
					return "status dtype %s" % str(arg.get("dtype"))
			"cleanse":
				if arg.get("status") != null and str(arg.get("status")) != "":
					var csid: String = str(arg.get("status"))
					if csid != "internal_injury" and not k.status.has(csid):
						return "unknown cleanse status %s" % csid
			"emit":
				var ev_name: String = str(arg.get("event", ""))
				if not CANONICAL_EVENTS.has(ev_name) or ev_name == "always":
					return "emit event %s" % ev_name
			"ground_tag":
				if str(arg.get("tag", "")) == "":
					return "ground_tag missing tag"
	for sub in act.then:
		if sub is EffectDef.ActionDef:
			var tr: String = _validate_action(k, sub as EffectDef.ActionDef)
			if tr != "":
				return tr
	for sub in act.otherwise:
		if sub is EffectDef.ActionDef:
			var or_s: String = _validate_action(k, sub as EffectDef.ActionDef)
			if or_s != "":
				return or_s
	return ""
