class_name CongPhap
extends RefCounted
## Cultivation techniques on a character: learning, slots, mastery, speed, power, bonuses and

static var _cfg_mutex: Mutex = Mutex.new()
static var _cfg_cache: Dictionary = {}
static var _last_gd_id: int = 0
static var _last_cfg: Dictionary = {}
static var _last_frozen: bool = false


static func _cfg(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	_cfg_mutex.lock()
	if (
		gid == _last_gd_id
		and is_instance_id_valid(gid)
		and is_same(instance_from_id(gid), gd)
		and not _last_cfg.is_empty()
	):
		if _last_frozen and is_frz:
			var fast_frz: Dictionary = _last_cfg
			_cfg_mutex.unlock()
			return fast_frz
		var reg_fast: DataRegistry = gd.registry
		var cp_chk: Variant = (
			gd.cong_phap_file() if (reg_fast != null and reg_fast.has_file("items_cong_phap")) else null
		)
		var el_chk: Variant = (
			gd.elements_file() if (reg_fast != null and reg_fast.has_file("character_elements")) else null
		)
		if (
			is_same(_last_cfg.reg, reg_fast)
			and is_same(_last_cfg.cp_file, cp_chk)
			and is_same(_last_cfg.get("el_file", null), el_chk)
		):
			_last_frozen = is_frz
			var fast: Dictionary = _last_cfg
			_cfg_mutex.unlock()
			return fast
	var reg: DataRegistry = gd.registry
	var cp_v: Variant = gd.cong_phap_file() if (reg != null and reg.has_file("items_cong_phap")) else null
	var el_v: Variant = gd.elements_file() if (reg != null and reg.has_file("character_elements")) else null
	var hit: Variant = _cfg_cache.get(gid)
	if hit is Dictionary and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd):
		var hd: Dictionary = hit as Dictionary
		if is_same(hd.reg, reg) and is_same(hd.cp_file, cp_v) and is_same(hd.get("el_file", null), el_v):
			_last_gd_id = gid
			_last_cfg = hd
			_last_frozen = is_frz
			_cfg_mutex.unlock()
			return hd
	_cfg_mutex.unlock()
	var cp_f: Dictionary = cp_v as Dictionary if cp_v is Dictionary else {}
	var el_f: Dictionary = el_v as Dictionary if el_v is Dictionary else {}
	var tiers_raw: Array = Array(cp_f.get("tiers", []))
	var tier_power_mult := PackedFloat64Array()
	tier_power_mult.resize(tiers_raw.size())
	for i in tiers_raw.size():
		var td: Dictionary = tiers_raw[i] as Dictionary
		tier_power_mult[i] = float(td.get("power_mult", 1.0))
	var harm: Dictionary = cp_f.get("harmony", {})
	var cycle: Array = Array(el_f.get("cycle", []))
	var cycle_len: int = cycle.size()
	var harmony_idx := {}
	var els_d: Dictionary = el_f.get("elements", {})
	for ek in els_d:
		var es: String = str(ek)
		var eidx: int = cycle.find(es)
		var arr := PackedInt32Array()
		if eidx >= 0:
			arr.append(eidx)
		harmony_idx[es] = arr
	for v_raw in Array(el_f.get("variants", [])):
		if v_raw is Dictionary:
			var vd: Dictionary = v_raw as Dictionary
			var vid: String = str(vd.get("id", ""))
			if vid != "" and not harmony_idx.has(vid):
				var reqs: Array = Array(vd.get("requires", []))
				var arr := PackedInt32Array()
				for r in reqs:
					var ridx: int = cycle.find(str(r))
					if ridx >= 0:
						arr.append(ridx)
				harmony_idx[vid] = arr
	var out := {
		"reg": reg,
		"cp_file": cp_v,
		"el_file": el_v,
		"strength_comp_mean": float(cp_f.get("strength_comp_mean", 50.0)),
		"strength_comp_divisor": float(cp_f.get("strength_comp_divisor", 100.0)),
		"strength_comp_body_share": float(cp_f.get("strength_comp_body_share", 0.5)),
		"bonus_layer_floor": float(cp_f.get("bonus_layer_floor", 0.5)),
		"body_factor_cap": float(cp_f.get("body_factor_cap", 2.0)),
		"no_tech_power": float(cp_f.get("no_tech_power", 0.5)),
		"power_layer_floor": float(cp_f.get("power_layer_floor", 0.5)),
		"tier_power_mult": tier_power_mult,
		"harmony_neutral": float(harm.get("neutral", 1.0)),
		"harmony_gen": float(harm.get("main_generates", 1.0)),
		"harmony_over": float(harm.get("overcoming", 1.0)),
		"cycle_len": cycle_len,
		"harmony_idx": harmony_idx,
	}
	_cfg_mutex.lock()
	if _cfg_cache.size() >= 16:
		var dead: Array = []
		for k_old in _cfg_cache:
			if not is_instance_id_valid(int(k_old)) or instance_from_id(int(k_old)) == null:
				dead.append(k_old)
		for k_old in dead:
			_cfg_cache.erase(k_old)
		if _cfg_cache.size() >= 16:
			_cfg_cache.clear()
	_cfg_cache[gid] = out
	_last_gd_id = gid
	_last_cfg = out
	_last_frozen = is_frz
	_cfg_mutex.unlock()
	return out


## The tier record of a definition.
static func tier_of(gd: GameData, def: Dictionary) -> Dictionary:
	return gd.cong_phap_tier(int(def.tier))


## Rule 4: teaches the technique of a manual at layer 1. Returns false if already known.
static func learn(c: Character, manual: Dictionary) -> bool:
	var key: String = str(manual.tech_id)
	if c.techniques.has(key):
		return false
	var def: Dictionary = {}
	for k in [
		"tech_id",
		"name",
		"tier",
		"tech_kind",
		"names",
		"layers",
		"bonuses",
		"passives",
		"abilities",
		"seal_clusters",
		"origin"
	]:
		def[k] = manual.get(k)
	if manual.has("effects") and manual.get("effects") is Array and not (manual.get("effects") as Array).is_empty():
		def["effects"] = (manual.get("effects") as Array).duplicate(true)
	if bool(manual.get("adapted_copy", false)):
		def["adapted_copy"] = true
	var tech_entry := {"def": def, "layer": 1, "mastery": 0.0, "seal_seasons": 0}
	if bool(manual.get("adapted_copy", false)):
		tech_entry["adapted_copy"] = true
	c.techniques[key] = tech_entry
	return true


## Rule 8 (amended 2026-11-27, user ruling) & 0.6 SYS-A14: usable if the technique names nothing (body/neutral),
## matches at least one root element/variant, or is an adapted_copy family lineage manual (-10% efficiency).
static func usable(c: Character, def: Dictionary, entry: Dictionary = {}) -> bool:
	if bool(def.get("adapted_copy", false)) or bool(entry.get("adapted_copy", false)):
		return true
	var names: Array = def.get("names", [])
	if names.is_empty():
		return true
	for id in names:
		if c.linh_can.has(str(id)):
			return true
	return false


## True when [param def]/[param entry] is usable strictly via the adapted_copy lineage root bypass (-10% efficiency).
static func is_adapted_bypass(c: Character, def: Dictionary, entry: Dictionary = {}) -> bool:
	if not (bool(def.get("adapted_copy", false)) or bool(entry.get("adapted_copy", false))):
		return false
	var names: Array = def.get("names", [])
	if names.is_empty():
		return false
	for id in names:
		if c.linh_can.has(str(id)):
			return false
	return true


## Efficiency multiplier: 0.90 (-10%) when using an adapted_copy bypass, 1.0 otherwise.
static func efficiency_mult(c: Character, def: Dictionary, entry: Dictionary = {}) -> float:
	return 0.90 if is_adapted_bypass(c, def, entry) else 1.0


## The technique entry in the main slot, or {} if the slot is empty or unusable.
static func main_entry(c: Character) -> Dictionary:
	var e: Dictionary = c.techniques.get(c.main_tech, {})
	if e.is_empty() or not usable(c, e.def, e):
		return {}
	return e


## Every slotted technique key, main first ("" slots skipped). The #6 slot counts only with a
static func slotted(c: Character) -> Array:
	var out: Array = []
	if c.main_tech != "":
		out.append(c.main_tech)
	if c.second_tech != "" and not main_entry(c).is_empty():
		out.append(c.second_tech)
	for k in c.aux_tech:
		if str(k) != "":
			out.append(str(k))
	return out


## Puts a known technique into a slot, or empties it with key "". [param slot] is "main",
static func set_slot(c: Character, gd: GameData, slot: String, index: int, key: String) -> Dictionary:
	var moving_up: bool = false
	if key != "":
		var e: Dictionary = c.techniques.get(key, {})
		if e.is_empty():
			return {"ok": false, "reason": "You do not know that technique."}
		if not usable(c, e.def, e):
			return {"ok": false, "reason": "Your root lacks what %s names." % e.def.name}
		var is_main: bool = str(e.def.tech_kind) == "main"
		if (slot == "aux" and is_main) or (slot != "aux" and not is_main):
			return {"ok": false, "reason": "%s does not fit that slot." % e.def.name}
		moving_up = slot == "main" and c.second_tech == key and main_entry(c).is_empty()
		if _held(c, key) and not _in_slot(c, slot, index, key) and not moving_up:
			return {"ok": false, "reason": "%s is already in a slot." % e.def.name}
	match slot:
		"main":
			c.main_tech = key
			if moving_up:
				c.second_tech = ""
		"second":
			if not c.has_capability(int(gd.cong_phap_file().second_main_capability)):
				return {"ok": false, "reason": "You have no second main slot."}
			c.second_tech = key
		"aux":
			if index < 0 or index >= c.aux_tech.size():
				return {"ok": false, "reason": "There are %d auxiliary slots." % c.aux_tech.size()}
			c.aux_tech[index] = key
		_:
			return {"ok": false, "reason": "Unknown slot %s." % slot}
	return {"ok": true, "reason": ""}


## True if the technique sits in any slot, including an inert #6 slot.
static func _held(c: Character, key: String) -> bool:
	return c.main_tech == key or c.second_tech == key or c.aux_tech.has(key)


static func _in_slot(c: Character, slot: String, index: int, key: String) -> bool:
	match slot:
		"main":
			return c.main_tech == key
		"second":
			return c.second_tech == key
	return index >= 0 and index < c.aux_tech.size() and str(c.aux_tech[index]) == key


## Average purity of a definition's owned named ids (`names` intersected with `c.linh_can`,
static func avg_purity(c: Character, def: Dictionary) -> float:
	var names: Array = def.get("names", [])
	if names.is_empty():
		if str(def.get("tech_kind", "")) == "body":
			return 0.0
		return c.linh_can.purity(c.linh_can.strongest_element())
	var owned: Array = []
	for id in names:
		var sid: String = str(id)
		if c.linh_can.has(sid):
			owned.append(sid)
	if owned.is_empty():
		if bool(def.get("adapted_copy", false)):
			return c.linh_can.purity(c.linh_can.strongest_element())
		return 0.0
	return c.linh_can.average_purity(owned)


## The lowest tier rank whose max realm is at or above the realm index.
static func par_tier(gd: GameData, realm_idx: int) -> int:
	for t in gd.cong_phap_file().tiers:
		if gd.realm_index(str(t.max_realm)) >= realm_idx:
			return int(t.rank)
	return 3


## g: the element-count gain, divided out of the normaliser (Formulas A).
static func count_gain(c: Character, gd: GameData) -> float:
	var cfg: Dictionary = gd.cong_phap_file()
	var n: int = maxi(c.linh_can.base_count(), 1)
	if n == 5 and c.realm_index == 0:
		return float(cfg.count_gain_qr_5)
	return float(cfg.count_gain[n - 1])


## Formulas A: tech_one for an entry, before the crude floor.
static func tech_one(c: Character, gd: GameData, entry: Dictionary) -> float:
	var cfg: Dictionary = gd.cong_phap_file()
	var def: Dictionary = entry.def
	var tier: Dictionary = tier_of(gd, def)
	var r: int = c.realm_index + 1
	var max_r: int = gd.realm_index(str(tier.max_realm)) + 1
	var cap: int = mini(3 * r, int(def.layers))
	var d: int = maxi(0, cap - int(entry.layer))
	var l: float = maxf(float(cfg.layer_speed_floor), 1.0 - float(cfg.layer_speed_penalty) * float(d))
	var edge: float = 1.0
	var beyond: float = 1.0
	if r <= max_r:
		edge = float(tier.speed_mult) / float(gd.cong_phap_tier(par_tier(gd, c.realm_index)).speed_mult)
	else:
		beyond = float(cfg.beyond_realm_mult)
	var match_v: float = avg_purity(c, def) / 100.0
	if match_v <= 0.0 and is_adapted_bypass(c, def, entry):
		match_v = c.linh_can.purity(c.linh_can.strongest_element()) / 100.0
	return float(cfg.tech_norm) / count_gain(c, gd) * edge * match_v * l * beyond * efficiency_mult(c, def, entry)


## The crude factor: no_cong_phap_mult x strongest base purity / 100.
static func crude(c: Character, gd: GameData) -> float:
	var best: float = c.linh_can.purity(c.linh_can.strongest_element())
	return float(gd.cultivation_rules().no_cong_phap_mult) * maxf(best, 1.0) / 100.0


## The tech term of the cultivation rate, as {mult, label}.
static func speed_factor(c: Character, gd: GameData) -> Dictionary:
	var floor_v: float = crude(c, gd)
	var e: Dictionary = main_entry(c)
	if e.is_empty():
		return {"mult": floor_v, "label": "No main method (crude)"}
	var one: float = tech_one(c, gd, e)
	var label: String = "%s (layer %d/%d)" % [e.def.name, int(e.layer), int(e.def.layers)]
	if c.realm_index > gd.realm_index(str(tier_of(gd, e.def).max_realm)):
		label += " [beyond its realm]"
	var mult: float = one
	if one < floor_v:
		mult = floor_v
		label += " [crude floor]"
	var second: Dictionary = c.techniques.get(c.second_tech, {})
	if not second.is_empty() and usable(c, second.def, second):
		mult += float(gd.cong_phap_file().second_main_mult) * tech_one(c, gd, second)
		label += " + %s" % second.def.name
	return {"mult": mult, "label": label}


## Formulas F: how well the cultivator understands a technique. 1.0 at average comprehension,
static func comp_strength(gd: GameData, comp: float) -> float:
	var cfg: Dictionary = gd.cong_phap_file()
	return 1.0 + (comp - float(cfg.strength_comp_mean)) / float(cfg.strength_comp_divisor)


## Formulas F: comp_strength for a body technique, which rests on the body more than on
static func body_comp_strength(gd: GameData, comp: float) -> float:
	return 1.0 + (comp_strength(gd, comp) - 1.0) * float(gd.cong_phap_file().strength_comp_body_share)


## Formulas C: tech_power for an already-resolved [param main_e] (empty dict when no usable main method).
static func tech_power_for_main(gd: GameData, main_e: Dictionary, comp: float) -> float:
	var cfg: Dictionary = _cfg(gd)
	var no_tp: float = float(cfg.no_tech_power)
	if main_e.is_empty():
		return no_tp
	var def: Dictionary = main_e.def
	var t_mults: PackedFloat64Array = cfg.tier_power_mult
	var t_mult: float = t_mults[clampi(int(def.tier), 0, t_mults.size() - 1)] if not t_mults.is_empty() else 1.0
	var p_floor: float = float(cfg.power_layer_floor)
	var layers_i: int = int(def.layers)
	var depth: float = 1.0 if layers_i <= 1 else float(int(main_e.layer) - 1) / float(layers_i - 1)
	var power: float = t_mult * (p_floor + (1.0 - p_floor) * depth)
	var c_str: float = 1.0 + (comp - float(cfg.strength_comp_mean)) / float(cfg.strength_comp_divisor)
	return maxf(no_tp, power * c_str)


## Formulas C: tech_power, read by spiritual power and Combat. [param comp] is effective ngộ
static func tech_power(c: Character, gd: GameData, comp: float) -> float:
	var me: Dictionary = main_entry(c)
	var base_tp: float = tech_power_for_main(gd, me, comp)
	if not me.is_empty() and is_adapted_bypass(c, me.def, me):
		var no_tp: float = float(_cfg(gd).no_tech_power)
		return maxf(no_tp, base_tp * 0.90)
	return base_tp


## The base elements a name counts as for harmony: itself, a derived variant's required
static func harmony_elements(gd: GameData, id: String) -> Array:
	if not gd.element(id).is_empty():
		return [id]
	return gd.variant(id).get("requires", [])


## H for an auxiliary art under a main method's names (rule 12): the worst relation over every
static func harmony(gd: GameData, art_names: Array, main_names: Array) -> float:
	var cfg: Dictionary = gd.cong_phap_file().harmony
	var cycle: Array = gd.element_cycle()
	if cycle.is_empty():
		return float(cfg.neutral)
	var worst: float = INF
	for a_id in art_names:
		for m_id in main_names:
			for a in harmony_elements(gd, str(a_id)):
				var ai: int = cycle.find(a)
				if ai < 0:
					continue
				for m in harmony_elements(gd, str(m_id)):
					var mi: int = cycle.find(m)
					if mi < 0:
						continue
					var d: int = posmod(ai - mi, cycle.size())
					var h: float = float(cfg.neutral)
					if d == 1:
						h = float(cfg.main_generates)
					elif d == 2 or d == 3:
						h = float(cfg.overcoming)
					worst = minf(worst, h)
	return float(cfg.neutral) if worst == INF else worst


## Formulas D: every slotted usable technique's bonuses, as {source, stat, value}.
static func bonus_lines(c: Character, gd: GameData, physique: float, comp: float) -> Array:
	var cfg: Dictionary = gd.cong_phap_file()
	var art_strength: float = comp_strength(gd, comp)
	var body_strength: float = body_comp_strength(gd, comp)
	var out: Array = []
	var main: Dictionary = main_entry(c)
	var main_names: Array = main.def.get("names", []) if not main.is_empty() else []
	for key in slotted(c):
		var e: Dictionary = c.techniques.get(key, {})
		if e.is_empty() or not usable(c, e.def, e):
			continue
		var def: Dictionary = e.def
		var is_body: bool = str(def.tech_kind) == "body"
		var layers_i: int = int(def.layers)
		var depth: float = 1.0 if layers_i <= 1 else float(int(e.layer) - 1) / float(layers_i - 1)
		var b: float = float(cfg.bonus_layer_floor) + (1.0 - float(cfg.bonus_layer_floor)) * depth
		var pur_v: float = avg_purity(c, def)
		if pur_v <= 0.0 and is_adapted_bypass(c, def, e):
			pur_v = c.linh_can.purity(c.linh_can.strongest_element())
		var f: float = (
			minf(float(cfg.body_factor_cap), 0.5 + physique / 100.0) if is_body else 0.5 + pur_v / 100.0
		)
		var h: float = 1.0
		if str(def.tech_kind) == "secret":
			h = harmony(gd, def.get("names", []), main_names)
		var eff_m: float = efficiency_mult(c, def, e)
		for bonus in def.get("bonuses", []):
			out.append(
				{
					"source": "Công pháp: %s" % def.name,
					"stat": str(bonus.stat),
					"value": float(bonus.value) * b * f * h * (body_strength if is_body else art_strength) * eff_m
				}
			)
	return out


static func _avg_purity_fast(lc: LinhCan, def: Dictionary, is_body: bool) -> float:
	var names_v: Variant = def.get("names")
	if not (names_v is Array) or (names_v as Array).is_empty():
		if is_body:
			return 0.0
		var el_d: Dictionary = lc.elements
		if el_d.is_empty():
			return lc.purity("")
		var rd_d: Dictionary = lc.road
		var best_p: float = -1.0
		for e in el_d:
			var p: float = float(el_d[e]) + float(rd_d.get(e, 0.0))
			if p > best_p:
				best_p = p
		return best_p
	var total_p: float = 0.0
	var cnt: int = 0
	var el_d2: Dictionary = lc.elements
	var var_d: Dictionary = lc.variants
	var rd_d2: Dictionary = lc.road
	for id in names_v as Array:
		var sid: String = id if id is String else str(id)
		if el_d2.has(sid):
			total_p += float(el_d2[sid]) + float(rd_d2.get(sid, 0.0))
			cnt += 1
		elif var_d.has(sid):
			total_p += float(var_d[sid]) + float(rd_d2.get(sid, 0.0))
			cnt += 1
	if cnt > 0:
		return total_p / float(cnt)
	if bool(def.get("adapted_copy", false)):
		var best_p2: float = 0.0
		for e_k in el_d2:
			var p2: float = float(el_d2[e_k]) + float(rd_d2.get(e_k, 0.0))
			if p2 > best_p2:
				best_p2 = p2
		return best_p2
	return 0.0


static func _harmony_fast(cfg: Dictionary, art_names: Array, main_names: Array) -> float:
	var clen: int = int(cfg.cycle_len)
	var h_neutral: float = float(cfg.harmony_neutral)
	if clen <= 0 or art_names.is_empty() or main_names.is_empty():
		return h_neutral
	var h_idx: Dictionary = cfg.harmony_idx
	var h_gen: float = float(cfg.harmony_gen)
	var h_over: float = float(cfg.harmony_over)
	var worst: float = INF
	for a_id in art_names:
		var a_arr_v: Variant = h_idx.get(a_id if a_id is String else str(a_id))
		if a_arr_v == null:
			continue
		var a_arr: PackedInt32Array = a_arr_v as PackedInt32Array
		if a_arr.is_empty():
			continue
		for m_id in main_names:
			var m_arr_v: Variant = h_idx.get(m_id if m_id is String else str(m_id))
			if m_arr_v == null:
				continue
			var m_arr: PackedInt32Array = m_arr_v as PackedInt32Array
			if m_arr.is_empty():
				continue
			for ai in a_arr:
				for mi in m_arr:
					var d: int = posmod(ai - mi, clen)
					var h: float = h_neutral
					if d == 1:
						h = h_gen
					elif d == 2 or d == 3:
						h = h_over
					if h < worst:
						worst = h
	return h_neutral if worst == INF else worst


static func _apply_entry_bonuses_numeric(
	e: Dictionary,
	lc: LinhCan,
	cfg: Dictionary,
	main_names: Array,
	physique: float,
	art_strength: float,
	body_strength: float,
	sheet: StatSheet
) -> void:
	var def: Dictionary = e.def
	var bonuses_v: Variant = def.get("bonuses")
	if not (bonuses_v is Array) or (bonuses_v as Array).is_empty():
		return
	var tkind: String = str(def.tech_kind)
	var is_body: bool = tkind == "body"
	var layers_i: int = int(def.layers)
	var depth: float = 1.0 if layers_i <= 1 else float(int(e.layer) - 1) / float(layers_i - 1)
	var b_floor: float = float(cfg.bonus_layer_floor)
	var b: float = b_floor + (1.0 - b_floor) * depth
	var is_adapted_flag: bool = bool(def.get("adapted_copy", false)) or bool(e.get("adapted_copy", false))
	var eff_m: float = 1.0
	var pur_fast: float = _avg_purity_fast(lc, def, is_body)
	if is_adapted_flag:
		var names_chk: Variant = def.get("names")
		if names_chk is Array and not (names_chk as Array).is_empty():
			var matched_root := false
			for nid in names_chk as Array:
				if lc.elements.has(nid) or lc.variants.has(nid):
					matched_root = true
					break
			if not matched_root:
				eff_m = 0.90
				if not is_body and pur_fast <= 0.0:
					var best_el_p: float = 0.0
					for ek_a in lc.elements:
						var ep_a: float = float(lc.elements[ek_a]) + float(lc.road.get(ek_a, 0.0))
						if ep_a > best_el_p:
							best_el_p = ep_a
					pur_fast = best_el_p
	var f: float = (
		minf(float(cfg.body_factor_cap), 0.5 + physique / 100.0)
		if is_body
		else (0.5 + pur_fast / 100.0)
	)
	var h: float = 1.0
	if tkind == "secret":
		var a_names_v: Variant = def.get("names")
		if a_names_v is Array and not (a_names_v as Array).is_empty() and not main_names.is_empty():
			h = _harmony_fast(cfg, a_names_v as Array, main_names)
		else:
			h = float(cfg.harmony_neutral)
	var scale_mult: float = b * f * h * (body_strength if is_body else art_strength) * eff_m
	for bonus in bonuses_v as Array:
		var bd: Dictionary = bonus as Dictionary
		sheet.add_numeric_mod(bd.stat if bd.stat is String else str(bd.stat), float(bd.value) * scale_mult)


## Fast numeric-only Công Pháp bonus application directly into [param sheet] (zero `"Công pháp: %s"` strings,
static func add_bonus_mods_numeric(c: Character, gd: GameData, physique: float, comp: float, sheet: StatSheet) -> void:
	if sheet == null or c == null:
		return
	var techs: Dictionary = c.techniques
	if techs.is_empty():
		return
	var main_key: String = c.main_tech
	var aux_arr: Array = c.aux_tech
	if main_key == "" and aux_arr.is_empty():
		return
	var lc: LinhCan = c.linh_can
	var main_e: Dictionary = {}
	var main_usable: bool = false
	var main_names: Array = []
	var main_has_bonuses: bool = false
	if main_key != "":
		var mv: Variant = techs.get(main_key)
		if mv is Dictionary and not (mv as Dictionary).is_empty():
			var md: Dictionary = mv as Dictionary
			var mdef: Dictionary = md.def
			var m_names_v: Variant = mdef.get("names")
			var ok_m: bool = bool(mdef.get("adapted_copy", false)) or bool(md.get("adapted_copy", false))
			if not ok_m:
				ok_m = true
				if m_names_v is Array and not (m_names_v as Array).is_empty():
					ok_m = false
					var el_d: Dictionary = lc.elements
					var var_d: Dictionary = lc.variants
					for id in m_names_v as Array:
						if el_d.has(id) or var_d.has(id):
							ok_m = true
							break
			if ok_m:
				main_e = md
				main_usable = true
				if m_names_v is Array:
					main_names = m_names_v as Array
				var mb_v: Variant = mdef.get("bonuses")
				main_has_bonuses = mb_v is Array and not (mb_v as Array).is_empty()
	# Fast exit when only main_tech is present and it has zero bonuses (common for Hoàng-tier NPCs).
	var sec_key: String = c.second_tech if main_usable else ""
	if not main_has_bonuses and sec_key == "":
		var any_aux: bool = false
		for raw_k in aux_arr:
			if raw_k is String and (raw_k as String) != "":
				any_aux = true
				break
			elif not (raw_k is String) and str(raw_k) != "":
				any_aux = true
				break
		if not any_aux:
			return
	var cfg: Dictionary = _cfg(gd)
	var art_strength: float = 1.0 + (comp - float(cfg.strength_comp_mean)) / float(cfg.strength_comp_divisor)
	var body_strength: float = 1.0 + (art_strength - 1.0) * float(cfg.strength_comp_body_share)
	if main_has_bonuses:
		_apply_entry_bonuses_numeric(main_e, lc, cfg, main_names, physique, art_strength, body_strength, sheet)
	if sec_key != "":
		var sv: Variant = techs.get(sec_key)
		if sv is Dictionary and not (sv as Dictionary).is_empty():
			var sd: Dictionary = sv as Dictionary
			var sb_v: Variant = sd.def.get("bonuses")
			if sb_v is Array and not (sb_v as Array).is_empty() and usable(c, sd.def, sd):
				_apply_entry_bonuses_numeric(sd, lc, cfg, main_names, physique, art_strength, body_strength, sheet)
	for raw_k in aux_arr:
		var ak: String = raw_k if raw_k is String else str(raw_k)
		if ak == "":
			continue
		var av: Variant = techs.get(ak)
		if av is Dictionary and not (av as Dictionary).is_empty():
			var ad: Dictionary = av as Dictionary
			var ab_v: Variant = ad.def.get("bonuses")
			if ab_v is Array and not (ab_v as Array).is_empty() and usable(c, ad.def, ad):
				_apply_entry_bonuses_numeric(ad, lc, cfg, main_names, physique, art_strength, body_strength, sheet)


## Formulas B: the cost of mastering layer [param k] of a definition at the current realm.
static func layer_cost(gd: GameData, def: Dictionary, k: int, realm_idx: int) -> float:
	var cfg: Dictionary = gd.cong_phap_file()
	var layer_realm: int = (k + 2) / 3
	var j: int = (k - 1) % 3
	var cost: float = (
		float(cfg.trio_cost[layer_realm - 1]) * float(cfg.layer_weights[j]) * float(tier_of(gd, def).layer_cost_mult)
	)
	if layer_realm < realm_idx + 1:
		cost *= float(cfg.catchup_mult)
	return cost


## True if layer [param k] needs a higher realm than the character holds (rule 5).
static func gated(c: Character, k: int) -> bool:
	return (k + 2) / 3 > c.realm_index + 1


## Formulas B: one season's gain. [param cultivating] is true in a cultivation season.
static func mastery_gain(gd: GameData, comp: float, cultivating: bool, slot_frac: float = 1.0) -> float:
	var cfg: Dictionary = gd.cong_phap_file()
	var act: float = 1.0 if cultivating else float(cfg.mastery_idle_frac)
	return float(cfg.mastery_base) * (1.0 + comp / float(cfg.mastery_comp_divisor)) * act * slot_frac


## Adds [param gain] to one entry's stored mastery and masters every affordable ungated layer.
static func add_mastery(c: Character, gd: GameData, entry: Dictionary, gain: float) -> int:
	var layers: int = int(entry.def.layers)
	var gained: int = 0
	if int(entry.layer) >= layers:
		entry.mastery = 0.0
		return 0
	entry.mastery = float(entry.mastery) + gain
	while int(entry.layer) < layers:
		var next: int = int(entry.layer) + 1
		var cost: float = layer_cost(gd, entry.def, next, c.realm_index)
		if gated(c, next):
			entry.mastery = minf(float(entry.mastery), cost)
			break
		if float(entry.mastery) + 1e-6 < cost:
			break
		entry.mastery = maxf(float(entry.mastery) - cost, 0.0)
		entry.layer = next
		gained += 1
	if int(entry.layer) >= layers:
		entry.mastery = 0.0
	return gained


## One season of mastery for every slotted technique, plus the seal season count of the main
static func season_tick(c: Character, gd: GameData, comp: float, cultivating: bool, db: WorldDB = null) -> Array:
	var cfg: Dictionary = gd.cong_phap_file()
	var advanced: Array = []
	if not c.main_tech.is_empty() and main_entry(c).is_empty():
		c.main_tech = ""
	for i in c.aux_tech.size():
		var aux: Dictionary = c.techniques.get(str(c.aux_tech[i]), {})
		if not aux.is_empty() and not usable(c, aux.def, aux):
			c.aux_tech[i] = ""
	var gp_mult: float = float(GreatProjects.study_mastery_mult(gd, db, c, c.location_id).mult) if db != null else 1.0
	for key in slotted(c):
		var e: Dictionary = c.techniques.get(key, {})
		if e.is_empty():
			continue
		var frac: float = float(cfg.second_main_mastery) if key == c.second_tech else 1.0
		if add_mastery(c, gd, e, mastery_gain(gd, comp, cultivating, frac) * gp_mult) > 0:
			advanced.append("%s reaches layer %d" % [e.def.name, int(e.layer)])
	if cultivating and not main_entry(c).is_empty():
		var main: Dictionary = main_entry(c)
		main.seal_seasons = int(main.get("seal_seasons", 0)) + 1
	return advanced


## Abilities unlocked now (rule 13): {ability_id, technique}.
static func unlocked_abilities(c: Character) -> Array:
	var out: Array = []
	for key in slotted(c):
		var e: Dictionary = c.techniques.get(key, {})
		if e.is_empty():
			continue
		for a in e.def.get("abilities", []):
			if int(e.layer) >= int(a.unlock_layer):
				out.append({"ability_id": str(a.ability_id), "technique": str(e.def.name)})
	return out


## Old saves: turns a record's single active manual into a known, slotted main method at
static func migrate_record(rec: Dictionary, db: WorldDB, gd: GameData) -> Dictionary:
	if rec.has("techniques"):
		return rec
	rec["techniques"] = {}
	rec["main_tech"] = ""
	var item: Dictionary = db.get_record("items", str(rec.get("cong_phap_id", "")))
	if item.is_empty():
		return rec
	var tier: Dictionary = gd.cong_phap_tier(int(item.get("tier", 0)))
	var key: String = str(item.id)
	item["tech_id"] = key
	item["tech_kind"] = "main"
	item["names"] = item.get("elements", [])
	item["layers"] = int(tier.layers)
	item["abilities"] = []
	item["seal_clusters"] = []
	item["origin"] = "generated"
	var def: Dictionary = {}
	for k in [
		"tech_id",
		"name",
		"tier",
		"tech_kind",
		"names",
		"layers",
		"bonuses",
		"passives",
		"abilities",
		"seal_clusters",
		"origin"
	]:
		def[k] = item.get(k)
	var layer: int = mini(3 * (int(rec.get("realm_index", 0)) + 1), int(tier.layers))
	rec.techniques[key] = {"def": def, "layer": layer, "mastery": 0.0, "seal_seasons": 0}
	rec["main_tech"] = key
	return rec
