class_name NativeFightUnpack
extends RefCounted
## Unpacks the Dictionary returned by [code]FightCore.run()[/code] into GDScript [FightResult], [FighterEnd],

## Maps sim/native log kind strings to [enum FightLogRow.Kind].
const LOG_KIND_BY_NAME := {
	"pulse": FightLogRow.Kind.PULSE,
	"art": FightLogRow.Kind.ART,
	"hit": FightLogRow.Kind.HIT,
	"tick": FightLogRow.Kind.TICK,
	"qi_tick": FightLogRow.Kind.QI_TICK,
	"stacks": FightLogRow.Kind.STACKS,
	"status": FightLogRow.Kind.STATUS,
	"soul": FightLogRow.Kind.SOUL,
	"cleanse": FightLogRow.Kind.CLEANSE,
	"effect": FightLogRow.Kind.EFFECT,
	"bank": FightLogRow.Kind.BANK,
	"cull": FightLogRow.Kind.CULL,
	"down": FightLogRow.Kind.DOWN,
	"step": FightLogRow.Kind.STEP,
	"empower": FightLogRow.Kind.EMPOWER,
	"reflect": FightLogRow.Kind.REFLECT,
	"return": FightLogRow.Kind.RETURN,
	"feed": FightLogRow.Kind.FEED,
	"escape": FightLogRow.Kind.ESCAPE,
	"movement": FightLogRow.Kind.MOVEMENT,
	"meter": FightLogRow.Kind.METER,
	"tal_ward": FightLogRow.Kind.TAL_WARD,
	"pb_start": FightLogRow.Kind.PB_START,
	"pb_interrupt": FightLogRow.Kind.PB_INTERRUPT,
	"fatigue": FightLogRow.Kind.FATIGUE,
	"evade": FightLogRow.Kind.EVADE,
	"rhythm": FightLogRow.Kind.RHYTHM,
	"miss": FightLogRow.Kind.MISS,
}


## Unpacks [param raw] from [code]FightCore.run()[/code] into a [FightResult] matching [method Fight.run]
static func to_fight_result(raw: Dictionary, a: FighterProfile, b: FighterProfile) -> FightResult:
	if raw.is_empty():
		push_error("NativeFightUnpack: empty raw result from FightCore.run")
		return null
	if raw.has("error") and str(raw["error"]) != "":
		push_error("NativeFightUnpack: FightCore.run error: %s" % str(raw["error"]))
		return null
	var r := FightResult.new()
	r.winner = _to_winner(raw.get("winner", FightResult.Winner.DRAW))
	r.ending = _to_ending(raw.get("ending", FightResult.Ending.DRAW))
	r.timed_out = bool(raw.get("timed_out", false))
	r.fled_side = _to_fled_side(raw.get("fled_side", "none"))
	r.t_ms = int(raw.get("t_ms", 0))
	r.seconds = float(r.t_ms) / 1000.0
	r.deciding_layer = int(raw.get("deciding_layer", -1))
	var a_arts: int = a.arts.size() if a != null else 0
	var b_arts: int = b.arts.size() if b != null else 0
	r.a_end = _unpack_end(raw.get("a_end"), raw.get("a_fired"), raw.get("a_meters"), raw.get("a_wound"), a_arts)
	r.b_end = _unpack_end(raw.get("b_end"), raw.get("b_fired"), raw.get("b_meters"), raw.get("b_wound"), b_arts)
	if raw.has("log") and raw["log"] is Array:
		r.log_rows = to_log_rows(raw["log"] as Array)
	if raw.has("notes"):
		r.notes = _to_packed_strings(raw["notes"])
	r.talisman_usages = _unpack_talisman_usages(raw.get("talisman_usages"))
	r.phu_bao_charges_used = _unpack_side_int_map(raw.get("phu_bao_charges_used"))
	r.blood_essence_hp_paid = _unpack_side_float_map(raw.get("blood_essence_hp_paid"))
	r.talisman_non_fire_reasons = _unpack_side_reason_map(raw.get("talisman_non_fire_reasons"))
	r.life_costs = _unpack_side_float_map(raw.get("life_costs"))
	var raw_lsf: Variant = raw.get("last_seen_foe_art_id")
	if raw_lsf is Dictionary:
		r.last_seen_foe_art_id = {
			"A": str((raw_lsf as Dictionary).get("A", "")), "B": str((raw_lsf as Dictionary).get("B", ""))
		}
	r.art_miss_summary = _unpack_art_miss_summary(raw.get("art_miss_summary"))
	return r


## Converts [param raw] from [code]FightCore.run()[/code] into a plain parity/paired comparison Dictionary:
static func to_parity_dict(raw: Dictionary) -> Dictionary:
	if raw.is_empty():
		return {"error": "empty raw result", "result": {}, "rows": []}
	if raw.has("error") and str(raw["error"]) != "":
		return {"error": str(raw["error"]), "result": {}, "rows": []}
	var winner_i: int = int(_to_winner(raw.get("winner", FightResult.Winner.DRAW)))
	var ending_i: int = int(_to_ending(raw.get("ending", FightResult.Ending.DRAW)))
	var timed_out: bool = bool(raw.get("timed_out", false))
	var fled_side: String = _to_fled_side(raw.get("fled_side", "none"))
	var win_str: String = _win_code(winner_i, ending_i, timed_out)
	var rows: Array = raw["log"] as Array if (raw.has("log") and raw["log"] is Array) else []
	var res_dict: Dictionary = {
		"t_ms": int(raw.get("t_ms", 0)),
		"win": win_str,
		"winner": winner_i,
		"ending": ending_i,
		"timed_out": timed_out,
		"fled_side": fled_side,
		"deciding_layer": int(raw.get("deciding_layer", -1)),
		"A": _end_to_parity_dict(raw.get("a_end"), raw.get("a_fired"), raw.get("a_meters")),
		"B": _end_to_parity_dict(raw.get("b_end"), raw.get("b_fired"), raw.get("b_meters")),
	}
	if raw.has("talisman_usages"):
		res_dict["talisman_usages"] = _unpack_talisman_usages(raw.get("talisman_usages"))
	if raw.has("phu_bao_charges_used"):
		res_dict["phu_bao_charges_used"] = _unpack_side_int_map(raw.get("phu_bao_charges_used"))
	if raw.has("blood_essence_hp_paid"):
		res_dict["blood_essence_hp_paid"] = _unpack_side_float_map(raw.get("blood_essence_hp_paid"))
	if raw.has("talisman_non_fire_reasons"):
		res_dict["talisman_non_fire_reasons"] = _unpack_side_reason_map(raw.get("talisman_non_fire_reasons"))
	if raw.has("life_costs"):
		res_dict["life_costs"] = _unpack_side_float_map(raw.get("life_costs"))
	return {"result": res_dict, "rows": rows}


## Unpacks an [Array] of sim-format plog rows into typed [FightLogRow] objects.
static func to_log_rows(raw_rows: Array) -> Array[FightLogRow]:
	var out: Array[FightLogRow] = []
	for item in raw_rows:
		if item is Array:
			var row: FightLogRow = to_log_row(item as Array)
			if row != null:
				out.append(row)
	return out


## Unpacks one sim-format plog row [Array] into a [FightLogRow] whose [method FightLogRow.to_array]
static func to_log_row(raw_row: Array) -> FightLogRow:
	if raw_row.size() < 3:
		return null
	var kind_name: String = str(raw_row[0])
	if not LOG_KIND_BY_NAME.has(kind_name):
		push_error("NativeFightUnpack: unknown log row kind '%s'" % kind_name)
		return null
	var row := FightLogRow.new()
	row.kind = LOG_KIND_BY_NAME[kind_name]
	row.t_ms = int(raw_row[1])
	row.side = str(raw_row[2])
	var val_start: int = 3
	match row.kind:
		FightLogRow.Kind.HIT, FightLogRow.Kind.EVADE, FightLogRow.Kind.MISS:
			if raw_row.size() >= 5:
				row.hit_kind = StringName(str(raw_row[3]))
				row.art_id = StringName(str(raw_row[4]))
			val_start = 5
		FightLogRow.Kind.STACKS, FightLogRow.Kind.STATUS:
			if raw_row.size() >= 5:
				row.other = str(raw_row[3])
				row.art_id = StringName(str(raw_row[4]))
			val_start = 5
		FightLogRow.Kind.ART, FightLogRow.Kind.TICK, FightLogRow.Kind.QI_TICK, FightLogRow.Kind.SOUL, FightLogRow.Kind.EFFECT, FightLogRow.Kind.BANK, FightLogRow.Kind.DOWN, FightLogRow.Kind.STEP, FightLogRow.Kind.EMPOWER, FightLogRow.Kind.FEED, FightLogRow.Kind.ESCAPE, FightLogRow.Kind.MOVEMENT, FightLogRow.Kind.METER, FightLogRow.Kind.TAL_WARD, FightLogRow.Kind.PB_START, FightLogRow.Kind.PB_INTERRUPT, FightLogRow.Kind.RHYTHM:
			if raw_row.size() >= 4:
				row.art_id = StringName(str(raw_row[3]))
			val_start = 4
		_:
			val_start = 3
	var n_vals: int = maxi(0, raw_row.size() - val_start)
	if n_vals > 0:
		if row.kind == FightLogRow.Kind.HIT and n_vals >= 10:
			var hit_vals := PackedFloat64Array()
			hit_vals.resize(6)
			for i in 6:
				hit_vals[i] = float(raw_row[val_start + i])
			row.values = hit_vals
			row.is_crit = float(raw_row[val_start + 6]) > 0.5
			row.ward_sh = float(raw_row[val_start + 7])
			row.body_sh = float(raw_row[val_start + 8])
			row.ward_drain = float(raw_row[val_start + 9])
		else:
			var vals := PackedFloat64Array()
			vals.resize(n_vals)
			for i in n_vals:
				vals[i] = float(raw_row[val_start + i])
			row.values = vals
	return row


static func _unpack_end(
	raw_end: Variant, raw_fired: Variant, raw_meters: Variant, raw_wound: Variant, art_count: int
) -> FighterEnd:
	var e := FighterEnd.new()
	if raw_end is PackedFloat64Array:
		var ev: PackedFloat64Array = raw_end
		if ev.size() >= 11:
			e.health = ev[0]
			e.linh_luc = ev[1]
			e.health_max = ev[2]
			e.linh_luc_base = ev[3]
			e.dealt = ev[4]
			e.spent = ev[5]
			e.fatigue = ev[6]
			e.healed = ev[7]
			e.ward_paid = ev[8]
			e.down = ev[9] > 0.5
			e.crossed = ev[10] > 0.5
			if ev.size() >= 12:
				e.dry_at_ms = int(ev[11])
	elif raw_end is Dictionary:
		var d: Dictionary = raw_end
		e.health = float(d.get("hp", d.get("health", 0.0)))
		e.linh_luc = float(d.get("qi", d.get("linh_luc", 0.0)))
		e.health_max = float(d.get("hp_max", d.get("health_max", 0.0)))
		e.linh_luc_base = float(d.get("qi_base", d.get("linh_luc_base", 0.0)))
		e.dealt = float(d.get("dealt", 0.0))
		e.spent = float(d.get("spent", 0.0))
		e.fatigue = float(d.get("fat", d.get("fatigue", 0.0)))
		e.healed = float(d.get("healed", 0.0))
		e.ward_paid = float(d.get("ward_paid", 0.0))
		e.dry_at_ms = int(d.get("dry_at_ms", -1))
		e.down = bool(d.get("down", false))
		e.crossed = bool(d.get("crossed", false))
		if raw_fired == null and d.has("fired"):
			raw_fired = d["fired"]
		if raw_meters == null and d.has("meters"):
			raw_meters = d["meters"]
		if raw_wound == null and d.has("wound"):
			raw_wound = d["wound"]
	if raw_wound != null:
		e.wound = _to_wound(raw_wound)
	else:
		e.wound = FighterEnd.Wound.NONE
	if raw_fired is PackedInt32Array:
		e.fired = (raw_fired as PackedInt32Array).duplicate()
	elif raw_fired is Array:
		var fa := PackedInt32Array()
		for v in raw_fired as Array:
			fa.append(int(v))
		e.fired = fa
	else:
		var zero_fired := PackedInt32Array()
		zero_fired.resize(art_count)
		e.fired = zero_fired
	if raw_meters is Dictionary:
		var md: Dictionary = raw_meters
		for mid in md:
			e.meters[str(mid)] = float(md[mid])
	return e


static func _end_to_parity_dict(raw_end: Variant, raw_fired: Variant, raw_meters: Variant) -> Dictionary:
	var out: Dictionary = {
		"hp": 0.0,
		"qi": 0.0,
		"hp_max": 0.0,
		"qi_base": 0.0,
		"dealt": 0.0,
		"spent": 0.0,
		"fat": 0.0,
		"healed": 0.0,
		"ward_paid": 0.0,
		"down": false,
		"crossed": false,
		"fired": [],
	}
	if raw_end is PackedFloat64Array:
		var ev: PackedFloat64Array = raw_end
		if ev.size() >= 11:
			out["hp"] = ev[0]
			out["qi"] = ev[1]
			out["hp_max"] = ev[2]
			out["qi_base"] = ev[3]
			out["dealt"] = ev[4]
			out["spent"] = ev[5]
			out["fat"] = ev[6]
			out["healed"] = ev[7]
			out["ward_paid"] = ev[8]
			out["down"] = ev[9] > 0.5
			out["crossed"] = ev[10] > 0.5
	elif raw_end is Dictionary:
		var d: Dictionary = raw_end
		out["hp"] = float(d.get("hp", d.get("health", 0.0)))
		out["qi"] = float(d.get("qi", d.get("linh_luc", 0.0)))
		out["hp_max"] = float(d.get("hp_max", d.get("health_max", 0.0)))
		out["qi_base"] = float(d.get("qi_base", d.get("linh_luc_base", 0.0)))
		out["dealt"] = float(d.get("dealt", 0.0))
		out["spent"] = float(d.get("spent", 0.0))
		out["fat"] = float(d.get("fat", d.get("fatigue", 0.0)))
		out["healed"] = float(d.get("healed", 0.0))
		out["ward_paid"] = float(d.get("ward_paid", 0.0))
		out["down"] = bool(d.get("down", false))
		out["crossed"] = bool(d.get("crossed", false))
		if raw_fired == null and d.has("fired"):
			raw_fired = d["fired"]
		if raw_meters == null and d.has("meters"):
			raw_meters = d["meters"]
	var fired_arr: Array = []
	if raw_fired is PackedInt32Array:
		for v in raw_fired as PackedInt32Array:
			fired_arr.append(int(v))
	elif raw_fired is Array:
		for v in raw_fired as Array:
			fired_arr.append(int(v))
	out["fired"] = fired_arr
	if raw_meters is Dictionary and not (raw_meters as Dictionary).is_empty():
		var m_copy: Dictionary = {}
		for mid in raw_meters as Dictionary:
			m_copy[str(mid)] = float((raw_meters as Dictionary)[mid])
		out["meters"] = m_copy
	return out


static func _to_winner(v: Variant) -> FightResult.Winner:
	if v is String or v is StringName:
		var s: String = str(v)
		if s == "A":
			return FightResult.Winner.A
		if s == "B":
			return FightResult.Winner.B
		return FightResult.Winner.DRAW
	match int(v):
		0:
			return FightResult.Winner.A
		1:
			return FightResult.Winner.B
		_:
			return FightResult.Winner.DRAW


static func _to_ending(v: Variant) -> FightResult.Ending:
	if v is String or v is StringName:
		var s: String = str(v)
		if s == "knockout":
			return FightResult.Ending.KNOCKOUT
		if s == "flight":
			return FightResult.Ending.FLIGHT
		return FightResult.Ending.DRAW
	match int(v):
		0:
			return FightResult.Ending.KNOCKOUT
		2:
			return FightResult.Ending.FLIGHT
		_:
			return FightResult.Ending.DRAW


static func _to_wound(v: Variant) -> FighterEnd.Wound:
	if v is String or v is StringName:
		var s: String = str(v).to_lower()
		if s == "grave":
			return FighterEnd.Wound.GRAVE
		if s == "mortal":
			return FighterEnd.Wound.MORTAL
		return FighterEnd.Wound.NONE
	match int(v):
		1:
			return FighterEnd.Wound.GRAVE
		2:
			return FighterEnd.Wound.MORTAL
		_:
			return FighterEnd.Wound.NONE


static func _to_fled_side(v: Variant) -> String:
	if v is String or v is StringName:
		var s: String = str(v)
		if s in ["none", "a", "b", "both"]:
			return s
		return "none"
	match int(v):
		1:
			return "a"
		2:
			return "b"
		3:
			return "both"
		_:
			return "none"


static func _win_code(winner_i: int, ending_i: int, timed_out: bool) -> String:
	if timed_out:
		return "time"
	if ending_i == int(FightResult.Ending.FLIGHT):
		return "flight"
	match winner_i:
		0:
			return "A"
		1:
			return "B"
		_:
			return "draw"


static func _to_packed_strings(v: Variant) -> PackedStringArray:
	if v is PackedStringArray:
		return (v as PackedStringArray).duplicate()
	var out := PackedStringArray()
	if v is Array:
		for item in v as Array:
			out.append(str(item))
	return out


static func _unpack_talisman_usages(v: Variant) -> Dictionary:
	var out: Dictionary = {"A": [], "B": []}
	if not (v is Dictionary):
		return out
	var d: Dictionary = v as Dictionary
	for side_key in ["A", "B"]:
		var raw_list: Variant = d.get(side_key)
		var list_out: Array = []
		if raw_list is Array:
			for raw_item in raw_list as Array:
				if raw_item is Dictionary:
					var item: Dictionary = raw_item as Dictionary
					var art_id: String = str(item.get("art_id", ""))
					var tpl: String = str(item.get("template", ""))
					(
						list_out
						. append(
							{
								"slot": int(item.get("slot", 0)),
								"art_id": art_id,
								"template": tpl if tpl != "" else art_id,
								"tier": int(item.get("tier", -1)),
								"free_slot": bool(item.get("free_slot", false)),
								"fired": int(item.get("fired", 0)),
								"stock_start": int(item.get("stock_start", -1)),
								"stock_left": int(item.get("stock_left", -1)),
							}
						)
					)
		out[side_key] = list_out
	return out


static func _unpack_side_int_map(v: Variant) -> Dictionary:
	var out: Dictionary = {"A": 0, "B": 0}
	if not (v is Dictionary):
		return out
	var d: Dictionary = v as Dictionary
	for side_key in ["A", "B"]:
		if d.has(side_key) and d[side_key] != null:
			out[side_key] = int(d[side_key])
	return out


static func _unpack_side_float_map(v: Variant) -> Dictionary:
	var out: Dictionary = {"A": 0.0, "B": 0.0}
	if not (v is Dictionary):
		return out
	var d: Dictionary = v as Dictionary
	for side_key in ["A", "B"]:
		if d.has(side_key) and d[side_key] != null:
			out[side_key] = float(d[side_key])
	return out


static func _unpack_side_reason_map(v: Variant) -> Dictionary:
	var out: Dictionary = {}
	var d: Dictionary = v as Dictionary if v is Dictionary else {}
	for side_key in ["A", "B"]:
		var reasons: Array[String] = []
		var raw_list: Variant = d.get(side_key)
		if raw_list is Array:
			for item in raw_list as Array:
				reasons.append(str(item))
		elif raw_list is PackedStringArray:
			for item in raw_list as PackedStringArray:
				reasons.append(item)
		out[side_key] = reasons
	return out


static func _unpack_art_miss_summary(v: Variant) -> Dictionary:
	var out: Dictionary = {"A": {}, "B": {}}
	if not (v is Dictionary):
		return out
	var d: Dictionary = v as Dictionary
	for side_key in ["A", "B"]:
		var side_out: Dictionary = {}
		var raw_side: Variant = d.get(side_key)
		if raw_side is Dictionary:
			for raw_aid in raw_side as Dictionary:
				var aid: String = str(raw_aid)
				var raw_ent: Variant = (raw_side as Dictionary)[raw_aid]
				if raw_ent is Dictionary:
					var ent: Dictionary = raw_ent as Dictionary
					var by_r: Dictionary = {}
					var raw_br: Variant = ent.get("by_reason")
					if raw_br is Dictionary:
						for rk in raw_br as Dictionary:
							by_r[str(rk)] = int((raw_br as Dictionary)[rk])
					side_out[aid] = {
						"first_t_ms": int(ent.get("first_t_ms", -1)),
						"first_reason": str(ent.get("first_reason", "")),
						"by_reason": by_r,
					}
		out[side_key] = side_out
	return out
