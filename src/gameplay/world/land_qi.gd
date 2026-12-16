class_name LandQi
extends RefCounted

## Land qi on the authored continent (design/gdd/travel-map.md rules 3-5, Formulas A and C). The qi itself is built
## once, offline, by tools/design/map/land_qi.py and stored with the map: each place carries "qi" (its tile part's
## five base shares summing to 100 and its variants outside the 100) beside its density, and world_continent.json
## holds the world means mu_e. This class reads them; it never recomputes Formula C.
##
## Formula A, the land layer of the element match: M4 = max(M4_min, 1 + k * sum_e q_e * (s_e / 100 - mu_e)),
## q_e = u_e * p_e / 100, over the 5 base elements and the 8 variants; u_e is 1 for an owned element and
## match_unowned_rate (0.5) when the purity comes only from rare sources (road purity on an unowned element). No ceiling.
##
## Usage:
## [codeblock]
## var m: Breakdown = LandQi.land_match(c, gd, place.get("qi", {}))
## print(m.total)   # 1.0 on a place without qi (the old generated world)
## [/codeblock]

const DATA_FILE := "world_map"
const CONTINENT_FILE := "world_continent"
const QI_MULT_MIN: float = 0.25
const QI_MULT_MAX: float = 5.0
const QI_MULT_DEFAULT: float = 1.0


## Returns the clamped divine land-qi multiplier ([code]qi_mult_divine[/code]) stored on [param place],
## or [constant QI_MULT_DEFAULT] ([code]1.0[/code]) when [param place] is empty or carries no override.
static func divine_mult(
	place: Dictionary, qi_min: float = QI_MULT_MIN, qi_max: float = QI_MULT_MAX
) -> float:
	if place.is_empty() or not place.has("qi_mult_divine"):
		return QI_MULT_DEFAULT
	var raw_f: float = float(place.get("qi_mult_divine", QI_MULT_DEFAULT))
	if is_nan(raw_f) or is_inf(raw_f):
		return QI_MULT_DEFAULT
	return clampf(raw_f, qi_min, qi_max)


## Resolves [param place]'s natural base density (D4) and scales it by [method divine_mult] when
## [code]qi_mult_divine[/code] is present, plus optional Storyteller [code]qi_mult[/code] when
## [param db] is supplied and [code]qi_mult != 1.0[/code]. Returns the resolved natural base
## unchanged when neither override is active.
static func effective_base_density(
	place: Dictionary, prefer_land_density: bool = false, db: WorldDB = null
) -> float:
	if place.is_empty():
		return 1.0
	var qi_v: Variant = place.get("qi", null)
	var qi_d: Dictionary = qi_v as Dictionary if qi_v is Dictionary else {}
	var has_ld: bool = qi_d.has("land_density")
	var has_d: bool = place.has("density")
	var base_d: float = 1.0
	if prefer_land_density:
		if has_ld:
			base_d = float(qi_d["land_density"])
		elif has_d:
			base_d = float(place["density"])
	else:
		if has_d:
			base_d = float(place["density"])
		elif has_ld:
			base_d = float(qi_d["land_density"])
	var res_d: float = base_d * divine_mult(place) if place.has("qi_mult_divine") else base_d
	if db != null:
		var world_qi: float = StorytellerRules.mult(db, "qi_mult") * DynamicAgesEngine.active_modifier(db, "qi_mult")
		if not is_equal_approx(world_qi, 1.0):
			res_d *= world_qi
	return res_d


static func _elem_q(lc: LinhCan, es: String, unowned: float) -> float:
	var p: float = lc.purity(es)
	if p <= 0.0:
		return 0.0
	return (1.0 if (lc.elements.has(es) or lc.variants.has(es)) else unowned) * p / 100.0


## Formula A's land match of [param c] on ground with [param qi] ({shares, variants}); 1.0 when qi is empty.
## Pass [param db] and [param place_id] to include Layer-2 Great Project element share push (`linh_mach_cu`).
static func land_match(
	c: Character, gd: GameData, qi: Dictionary, db: WorldDB = null, place_id: String = ""
) -> Breakdown:
	var b := Breakdown.new("Land match")
	if qi.is_empty() or not qi.has("shares"):
		b.base("No land qi here", 1.0)
		return b
	var cfg: Dictionary = gd.file(DATA_FILE).get("match", {})
	var mu: Dictionary = gd.file(CONTINENT_FILE).get("mu", {})
	var k: float = float(cfg.get("match_gain", 1.0))
	var unowned: float = float(cfg.get("match_unowned_rate", 0.5))
	var shares: Dictionary = qi.get("shares", {})
	var variants: Dictionary = qi.get("variants", {})
	var sum: float = 0.0
	for e in mu:
		var q: float = _elem_q(c.linh_can, str(e), unowned)
		if q > 0.0:
			sum += q * (float(shares.get(e, variants.get(e, 0.0))) / 100.0 - float(mu[e]))
	b.base("Land", 1.0)
	b.add("Elements of the ground (Formula A)", k * sum)
	b.clamp_to(float(cfg.get("match_land_min", 0.8)), INF)
	var l3: float = 0.0
	var cs3: float = float(cfg.get("share_cap_l3", 80))
	var names: PackedStringArray = []
	for item in active_layer3(qi):
		for e in item.get("push", {}):
			var q: float = _elem_q(c.linh_can, str(e), unowned)
			if q > 0.0:
				l3 += k * q * minf(cs3, float(item.push[e])) / 100.0
		names.append(str(item.name))
	if l3 > 0.0:
		b.add("Layer 3: %s (Formula B)" % ", ".join(names), minf(float(cfg.get("match_cap_l3", 0.3)), l3))
	var works: float = MapWorks.match_gain(gd, qi, c, db, place_id)
	if works > 0.0:
		b.add("Layers 2 and 1: works pushing the ground (Formula B)", works)
	b.clamp_to(float(cfg.get("match_stack_min", 0.8)), INF)
	return b


## Numeric fast path for Formula A + B land match of [param c] on ground with [param qi] (zero Breakdown or string
## allocations; exact float parity with [method land_match].total).
static func land_match_total(
	c: Character, gd: GameData, qi: Dictionary, db: WorldDB = null, place_id: String = ""
) -> float:
	if qi.is_empty() or not qi.has("shares"):
		return 1.0
	var cfg: Dictionary = gd.file(DATA_FILE).get("match", {})
	var mu: Dictionary = gd.file(CONTINENT_FILE).get("mu", {})
	var k: float = float(cfg.get("match_gain", 1.0))
	var unowned: float = float(cfg.get("match_unowned_rate", 0.5))
	var lc: LinhCan = c.linh_can
	var shares: Dictionary = qi.get("shares", {})
	var variants: Dictionary = qi.get("variants", {})
	var sum: float = 0.0
	for e in mu:
		var q: float = _elem_q(lc, str(e), unowned)
		if q > 0.0:
			sum += q * (float(shares.get(e, variants.get(e, 0.0))) / 100.0 - float(mu[e]))
	var total: float = maxf(float(cfg.get("match_land_min", 0.8)), 1.0 + k * sum)
	if qi.has("layer3"):
		var l3: float = 0.0
		var cs3: float = float(cfg.get("share_cap_l3", 80))
		for item in Array(qi["layer3"]):
			if not bool(item.get("active", false)):
				continue
			var push_v: Variant = item.get("push", null)
			if push_v is Dictionary:
				for e in push_v as Dictionary:
					var q: float = _elem_q(lc, str(e), unowned)
					if q > 0.0:
						l3 += k * q * minf(cs3, float((push_v as Dictionary)[e])) / 100.0
		if l3 > 0.0:
			total += minf(float(cfg.get("match_cap_l3", 0.3)), l3)
	if qi.has("layer2") or qi.has("layer1") or (db != null and place_id != "" and db.count(GreatProjects.TABLE) > 0):
		var works: float = MapWorks.match_gain(gd, qi, c, db, place_id)
		if works > 0.0:
			total += works
	return maxf(float(cfg.get("match_stack_min", 0.8)), total)


## Precomputes the character's non-zero purity weights once for batch [method land_match_total_ctx] evaluation
## across all known places (100% bit-identical summation order to [method land_match_total]).
static func prepare_match_context(c: Character, gd: GameData) -> Dictionary:
	var cfg: Dictionary = gd.file(DATA_FILE).get("match", {})
	var mu: Dictionary = gd.file(CONTINENT_FILE).get("mu", {})
	var unowned: float = float(cfg.get("match_unowned_rate", 0.5))
	var elems := PackedStringArray()
	var qs := PackedFloat64Array()
	var mus := PackedFloat64Array()
	var q_by_el := {}
	for e in mu:
		var es: String = str(e)
		var q: float = _elem_q(c.linh_can, es, unowned)
		if q > 0.0:
			elems.append(es)
			qs.append(q)
			mus.append(float(mu[e]))
			q_by_el[es] = q
	return {
		"k": float(cfg.get("match_gain", 1.0)),
		"floor_v": float(cfg.get("match_land_min", 0.8)),
		"unowned": unowned,
		"cs3": float(cfg.get("share_cap_l3", 80)),
		"mcap3": float(cfg.get("match_cap_l3", 0.3)),
		"stack_min": float(cfg.get("match_stack_min", 0.8)),
		"elems": elems,
		"qs": qs,
		"mus": mus,
		"q_by_el": q_by_el,
	}


## Batch fast path for [method land_match_total] using a precomputed [method prepare_match_context] dictionary.
## Pass [param db] and [param place_id] to include Layer-2 Great Project element share push (`linh_mach_cu`).
static func land_match_total_ctx(
	ctx: Dictionary, c: Character, gd: GameData, qi: Dictionary, db: WorldDB = null, place_id: String = ""
) -> float:
	if qi.is_empty() or not qi.has("shares"):
		return 1.0
	var shares: Dictionary = qi.get("shares", {})
	var variants: Dictionary = qi.get("variants", {})
	var elems: PackedStringArray = ctx.elems
	var qs: PackedFloat64Array = ctx.qs
	var mus: PackedFloat64Array = ctx.mus
	var sum: float = 0.0
	for i in elems.size():
		var e: String = elems[i]
		sum += qs[i] * ((float(shares[e]) if shares.has(e) else float(variants.get(e, 0.0))) / 100.0 - mus[i])
	var k: float = float(ctx.k)
	var total: float = maxf(float(ctx.floor_v), 1.0 + k * sum)
	if qi.has("layer3"):
		var l3: float = 0.0
		var cs3: float = float(ctx.cs3)
		var q_by_el: Dictionary = ctx.q_by_el
		var lc: LinhCan = c.linh_can
		var unowned: float = float(ctx.unowned)
		for item in Array(qi["layer3"]):
			if not bool(item.get("active", false)):
				continue
			var push_v: Variant = item.get("push", null)
			if push_v is Dictionary:
				for e in push_v as Dictionary:
					var es: String = str(e)
					var qv: Variant = q_by_el.get(es)
					var q: float = float(qv) if qv != null else _elem_q(lc, es, unowned)
					if q > 0.0:
						l3 += k * q * minf(cs3, float((push_v as Dictionary)[e])) / 100.0
		if l3 > 0.0:
			total += minf(float(ctx.mcap3), l3)
	if qi.has("layer2") or qi.has("layer1") or (db != null and place_id != "" and db.count(GreatProjects.TABLE) > 0):
		var works: float = MapWorks.match_gain(gd, qi, c, db, place_id)
		if works > 0.0:
			total += works
	return maxf(float(ctx.stack_min), total)


## Formula B's stacked density for [param c] at ground with [param qi] and land density [param d4], with the
## personal [param density_bonus]: D4 + layer 3 + layers 2 and 1 + density_bonus, with no overall cap (user decision
## 2026-11-24: D_cap removed) except on settled ground (a settlement, not a sect seat), settled_density_cap. {total, lines}.
## Pass [param db] and [param place_id] to include Great Project `tu_linh_dai_tran` (`ΔD2u` + `settled_density_cap` lift)
## and `linh_mach_cu` (`ΔD2p`). Pass [param qi_mult_divine] >= 0.0 to specify the divine land-qi multiplier explicitly
## (or omit / pass < 0.0 to read [method divine_mult] from [param db] when [param place_id] is non-empty); when the
## effective multiplier exceeds 1.0 on settled ground, the settled cap is raised to at least [param d4].
static func stacked_density(
	gd: GameData,
	c: Character,
	qi: Dictionary,
	d4: float,
	density_bonus: float,
	l1u_arrays: float = 0.0,
	power_pct: float = 0.0,
	db: WorldDB = null,
	place_id: String = "",
	qi_mult_divine: float = -1.0
) -> Dictionary:
	var lines: Array = []
	var l3: float = layer3_density(gd, qi) if not qi.is_empty() else 0.0
	var grade: int = int(qi.get("residences", {}).get(c.id if c != null else "", {}).get("grade", 0))
	var has_gp: bool = db != null and place_id != "" and db.count(GreatProjects.TABLE) > 0
	var eff_mult: float = QI_MULT_DEFAULT
	if is_nan(qi_mult_divine) or is_inf(qi_mult_divine):
		eff_mult = QI_MULT_DEFAULT
	elif qi_mult_divine >= 0.0:
		eff_mult = clampf(qi_mult_divine, QI_MULT_MIN, QI_MULT_MAX)
	elif db != null and place_id != "":
		eff_mult = divine_mult(db.peek_record("places", place_id))
	var w: Dictionary = (
		MapWorks.density(gd, qi, c, grade, l1u_arrays, power_pct, db, place_id)
		if (not qi.is_empty() or has_gp)
		else {"l2": 0.0, "l1": l1u_arrays, "lines": []}
	)
	var world_qi_mult: float = (
		StorytellerRules.mult(db, "qi_mult", gd) * DynamicAgesEngine.active_modifier(db, "qi_mult", gd)
	) if db != null else 1.0
	var has_world_qi: bool = not is_equal_approx(world_qi_mult, 1.0)
	var eff_d4: float = d4 * world_qi_mult if has_world_qi else d4
	var cap: float = INF
	var cap_lift: float = 0.0
	var cap_lift_label: String = ""
	if bool(qi.get("settled", false)):
		cap = float(MapWorks.cfg(gd).get("settled_density_cap", 1.8))
		if has_gp:
			var sl: Dictionary = GreatProjects.settled_cap_lift(gd, db, place_id)
			if bool(sl.active):
				cap_lift = float(sl.lift)
				cap_lift_label = str(sl.label)
				cap += cap_lift
		if eff_mult > QI_MULT_DEFAULT:
			cap = maxf(cap, eff_d4)
		if has_world_qi and world_qi_mult > 1.0:
			cap = maxf(cap, eff_d4)
	var raw: float = eff_d4 + l3 + float(w.l2) + float(w.l1) + density_bonus
	if has_world_qi:
		lines.append("storyteller qi ×%.2f" % world_qi_mult)
	if l3 > 0.0:
		lines.append("layer 3 +%.2f" % l3)
	if float(w.l2) > 0.0:
		lines.append("layer 2 +%.2f" % float(w.l2))
	for wl in Array(w.get("lines", [])):
		if str(wl).begins_with("Great Project"):
			lines.append(str(wl))
	if float(w.l1) > 0.0:
		lines.append("layer 1 +%.2f" % float(w.l1))
	if cap_lift > 0.0:
		lines.append("settled cap lifted +%.3f (%s -> %.3f)" % [cap_lift, cap_lift_label, cap])
	if raw > cap:
		lines.append("capped at %.2f" % cap)
	return {"total": minf(cap, raw), "lines": lines, "cap": cap, "cap_lift": cap_lift}


## The active layer-3 items of a place's qi (a famous blessed land, or a hidden one once found).
static func active_layer3(qi: Dictionary) -> Array:
	return Array(qi.get("layer3", [])).filter(func(x): return bool(x.get("active", false)))


## Formula B's layer-3 density add for a place's qi: min(c3, sum of the active items' dD).
static func layer3_density(gd: GameData, qi: Dictionary) -> float:
	var add: float = 0.0
	for item in active_layer3(qi):
		add += float(item.get("dD", 0.0))
	return minf(float(gd.file(DATA_FILE).get("match", {}).get("density_cap_l3", 1.0)), add)
