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


## Formula A's land match of [param c] on ground with [param qi] ({shares, variants}); 1.0 when qi is empty.
## Pass [param db] and [param place_id] to include Layer-2 Great Project element share push (`linh_mach_cu`).
static func land_match(c: Character, gd: GameData, qi: Dictionary, db: WorldDB = null, place_id: String = "") -> Breakdown:
	var b := Breakdown.new("Land match")
	if qi.is_empty() or not qi.has("shares"):
		b.base("No land qi here", 1.0)
		return b
	var cfg: Dictionary = gd.file(DATA_FILE).get("match", {})
	var mu: Dictionary = gd.file(CONTINENT_FILE).get("mu", {})
	var k: float = float(cfg.get("match_gain", 1.0))
	var floor_v: float = float(cfg.get("match_land_min", 0.8))
	var unowned: float = float(cfg.get("match_unowned_rate", 0.5))
	var sum: float = 0.0
	var shares: Dictionary = qi.get("shares", {})
	var variants: Dictionary = qi.get("variants", {})
	for e in mu:
		var p: float = c.linh_can.purity(str(e))
		if p <= 0.0:
			continue
		var owned: bool = c.linh_can.elements.has(str(e)) or c.linh_can.variants.has(str(e))
		var q: float = (1.0 if owned else unowned) * p / 100.0
		var s: float = float(shares.get(e, variants.get(e, 0.0)))
		sum += q * (s / 100.0 - float(mu[e]))
	b.base("Land", 1.0)
	b.add("Elements of the ground (Formula A)", k * sum)
	b.clamp_to(floor_v, INF)
	# Formula B, layer 3: an active blessed land or secret pushes shares (not renormalised), its gain capped at m3
	var l3: float = 0.0
	var cs3: float = float(cfg.get("share_cap_l3", 80))
	var names: PackedStringArray = []
	for item in active_layer3(qi):
		for e in item.get("push", {}):
			var p: float = c.linh_can.purity(str(e))
			if p <= 0.0:
				continue
			var owned: bool = c.linh_can.elements.has(str(e)) or c.linh_can.variants.has(str(e))
			l3 += k * (1.0 if owned else unowned) * p / 100.0 * minf(cs3, float(item.push[e])) / 100.0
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
static func land_match_total(c: Character, gd: GameData, qi: Dictionary, db: WorldDB = null, place_id: String = "") -> float:
	if qi.is_empty() or not qi.has("shares"):
		return 1.0
	var cfg: Dictionary = gd.file(DATA_FILE).get("match", {})
	var mu: Dictionary = gd.file(CONTINENT_FILE).get("mu", {})
	var k: float = float(cfg.get("match_gain", 1.0))
	var floor_v: float = float(cfg.get("match_land_min", 0.8))
	var unowned: float = float(cfg.get("match_unowned_rate", 0.5))
	var lc: LinhCan = c.linh_can
	var lc_el: Dictionary = lc.elements
	var lc_var: Dictionary = lc.variants
	var sum: float = 0.0
	var shares: Dictionary = qi.get("shares", {})
	var variants: Dictionary = qi.get("variants", {})
	for e in mu:
		var es: String = str(e)
		var p: float = lc.purity(es)
		if p <= 0.0:
			continue
		var owned: bool = lc_el.has(es) or lc_var.has(es)
		var q: float = (1.0 if owned else unowned) * p / 100.0
		var s: float = float(shares.get(e, variants.get(e, 0.0)))
		sum += q * (s / 100.0 - float(mu[e]))
	var total: float = maxf(floor_v, 1.0 + k * sum)
	if qi.has("layer3"):
		var l3: float = 0.0
		var cs3: float = float(cfg.get("share_cap_l3", 80))
		for item in Array(qi["layer3"]):
			if not bool(item.get("active", false)):
				continue
			var push_v: Variant = item.get("push", null)
			if push_v is Dictionary:
				var push_d: Dictionary = push_v as Dictionary
				for e in push_d:
					var es: String = str(e)
					var p: float = lc.purity(es)
					if p <= 0.0:
						continue
					var owned: bool = lc_el.has(es) or lc_var.has(es)
					l3 += k * (1.0 if owned else unowned) * p / 100.0 * minf(cs3, float(push_d[e])) / 100.0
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
	var k: float = float(cfg.get("match_gain", 1.0))
	var floor_v: float = float(cfg.get("match_land_min", 0.8))
	var unowned: float = float(cfg.get("match_unowned_rate", 0.5))
	var cs3: float = float(cfg.get("share_cap_l3", 80))
	var mcap3: float = float(cfg.get("match_cap_l3", 0.3))
	var stack_min: float = float(cfg.get("match_stack_min", 0.8))
	var lc: LinhCan = c.linh_can
	var lc_el: Dictionary = lc.elements
	var lc_var: Dictionary = lc.variants
	var elems := PackedStringArray()
	var qs := PackedFloat64Array()
	var mus := PackedFloat64Array()
	var q_by_el: Dictionary = {}
	for e in mu:
		var es: String = str(e)
		var p: float = lc.purity(es)
		if p <= 0.0:
			continue
		var owned: bool = lc_el.has(es) or lc_var.has(es)
		var q: float = (1.0 if owned else unowned) * p / 100.0
		elems.append(es)
		qs.append(q)
		mus.append(float(mu[e]))
		q_by_el[es] = q
	return {
		"k": k, "floor_v": floor_v, "unowned": unowned, "cs3": cs3, "mcap3": mcap3, "stack_min": stack_min,
		"elems": elems, "qs": qs, "mus": mus, "q_by_el": q_by_el,
	}


## Batch fast path for [method land_match_total] using a precomputed [method prepare_match_context] dictionary.
## Pass [param db] and [param place_id] to include Layer-2 Great Project element share push (`linh_mach_cu`).
static func land_match_total_ctx(ctx: Dictionary, c: Character, gd: GameData, qi: Dictionary, db: WorldDB = null, place_id: String = "") -> float:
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
		var s: float = float(shares[e]) if shares.has(e) else float(variants.get(e, 0.0))
		sum += qs[i] * (s / 100.0 - mus[i])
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
				var push_d: Dictionary = push_v as Dictionary
				for e in push_d:
					var es: String = str(e)
					var qv: Variant = q_by_el.get(es)
					if qv != null:
						l3 += k * float(qv) * minf(cs3, float(push_d[e])) / 100.0
					else:
						var p: float = lc.purity(es)
						if p <= 0.0:
							continue
						var owned: bool = lc.elements.has(es) or lc.variants.has(es)
						l3 += k * (1.0 if owned else unowned) * p / 100.0 * minf(cs3, float(push_d[e])) / 100.0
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
## and `linh_mach_cu` (`ΔD2p`).
static func stacked_density(gd: GameData, c: Character, qi: Dictionary, d4: float, density_bonus: float, l1u_arrays: float = 0.0, power_pct: float = 0.0, db: WorldDB = null, place_id: String = "") -> Dictionary:
	var lines: Array = []
	var l3: float = layer3_density(gd, qi) if not qi.is_empty() else 0.0
	var grade: int = int(qi.get("residences", {}).get(c.id if c != null else "", {}).get("grade", 0))
	var w: Dictionary = MapWorks.density(gd, qi, c, grade, l1u_arrays, power_pct, db, place_id) if (not qi.is_empty() or (db != null and place_id != "" and db.count(GreatProjects.TABLE) > 0)) else {"l2": 0.0, "l1": l1u_arrays, "lines": []}
	var cap: float = INF
	var cap_lift: float = 0.0
	var cap_lift_label: String = ""
	if bool(qi.get("settled", false)):
		cap = float(MapWorks.cfg(gd).get("settled_density_cap", 1.8))
		if db != null and place_id != "" and db.count(GreatProjects.TABLE) > 0:
			var sl: Dictionary = GreatProjects.settled_cap_lift(gd, db, place_id)
			if bool(sl.active):
				cap_lift = float(sl.lift)
				cap_lift_label = str(sl.label)
				cap += cap_lift
	var raw: float = d4 + l3 + float(w.l2) + float(w.l1) + density_bonus
	if l3 > 0.0:
		lines.append("layer 3 +%.2f" % l3)
	if float(w.l2) > 0.0:
		lines.append("layer 2 +%.2f" % float(w.l2))
	for wl in Array(w.get("lines", [])):
		var ws: String = str(wl)
		if ws.begins_with("Great Project"):
			lines.append(ws)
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
