class_name LinhCan
extends RefCounted
## A cultivator's spiritual root (linh căn): a purity per base element plus the owned variant roots

## Variant ids moved to the Way (design/gdd/linh-can.md rule 16) are dropped by [method migrate_record].

## Base element id -> owned purity (birth, pills, fruits; 10+). Absent elements are not stored.
var elements: Dictionary = {}
## Variant id -> purity before road purity (a derived variant's is recomputed from its parents).
var variants: Dictionary = {}
## Element or variant id -> purity granted by the Đạo Đồ's roads (owned or not). Added by [method purity].
var road: Dictionary = {}
## Every variant id that has rolled or been marked rolled.
var rolled: Array = []
## Variant ids a Self-made life left unpicked: they never roll, not even by Awakening.
var declined: Array = []

const _MAX_LAND_CACHE: int = 64

## Per-GameData lookup cache for [method province_land]: instance_id -> {src, by_prov, by_place, means}.
static var _land_cache: Dictionary = {}
static var _land_mutex: Mutex = Mutex.new()


## Resolves a birthplace [param place] Dictionary ("province_id", "continent_id", or "tile") to its
static func province_land(gd: GameData, place: Dictionary) -> Dictionary:
	if place.is_empty():
		return {}
	var cache: Dictionary = _province_land_cache(gd)
	var means: Dictionary = cache.means
	if means.is_empty():
		return {}
	var by_prov: Dictionary = cache.by_prov
	var by_place: Dictionary = cache.by_place
	var prov: Dictionary = {}
	var pid: String = str(place.get("province_id", ""))
	if pid != "":
		prov = by_prov.get(pid, {})
	if prov.is_empty() and place.has("continent_id"):
		prov = by_place.get(int(place.continent_id), {})
	if prov.is_empty() and place.has("tile"):
		var raw_tile: Variant = place.tile
		var t: Vector2i = raw_tile if raw_tile is Vector2i else Vector2i(int(raw_tile[0]), int(raw_tile[1]))
		var near: String = Provinces.nearest_land(gd, t)
		if near != "":
			prov = by_prov.get(near, {})
	if prov.is_empty():
		return {}
	var land_qi: Dictionary = prov.get("land_qi", {})
	if land_qi.is_empty():
		return {}
	return {"land_qi": land_qi, "variant_max": prov.get("variant_max", {}), "means": means}


## Formulas A2: per-element land factor `f_e` in `[land_factor_min, land_factor_max]` for every base
static func land_factors(gd: GameData, land: Dictionary) -> Dictionary:
	var cycle: Array = gd.element_cycle()
	var out: Dictionary = {}
	var land_qi: Dictionary = land.get("land_qi", {})
	var means: Dictionary = land.get("means", {})
	if land.is_empty() or land_qi.is_empty() or means.is_empty():
		for e in cycle:
			out[e] = 1.0
		return out
	var cfg: Dictionary = gd.attributes().linh_can
	var land_k: float = float(cfg.get("land_k", 1.0))
	var f_min: float = float(cfg.get("land_factor_min", 0.25))
	var f_max: float = float(cfg.get("land_factor_max", 3.0))
	var tilt: float = float(cfg.get("variant_parts_tilt", 0.5))
	var vmax: Dictionary = land.get("variant_max", {})
	var extra: Dictionary = {}
	if tilt != 0.0 and not vmax.is_empty():
		for def in gd.variant_defs():
			var vid: String = str(def.id)
			var req: Array = def.get("requires", [])
			if req.is_empty() or vid == "hon_don":
				continue
			var qv: float = float(vmax.get(vid, 0.0))
			if qv <= 0.0:
				continue
			for e in req:
				var es: String = str(e)
				extra[es] = float(extra.get(es, 0.0)) + tilt * qv
	for e in cycle:
		var es: String = str(e)
		var mean_e: float = float(means.get(es, 0.0))
		if mean_e <= 0.0:
			out[es] = 1.0
			continue
		var s_prime: float = float(land_qi.get(es, 0.0)) + float(extra.get(es, 0.0))
		out[es] = clampf(1.0 + land_k * (s_prime - mean_e) / mean_e, f_min, f_max)
	return out


## Formulas D4: birth-roll chance multiplier `b_v = clamp(1 + variant_land_k * q_v / 10, 1, variant_land_max)`
static func variant_land_boost(gd: GameData, variant_id: String, land: Dictionary) -> float:
	if land.is_empty() or variant_id == "hon_don" or variant_id == "huyet" or variant_id == "hu_khong":
		return 1.0
	var qv: float = float(land.get("variant_max", {}).get(variant_id, 0.0))
	if qv <= 0.0:
		return 1.0
	var cfg: Dictionary = gd.attributes().linh_can
	var k: float = float(cfg.get("variant_land_k", 1.0))
	var b_max: float = float(cfg.get("variant_land_max", 5.0))
	return clampf(1.0 + k * qv / 10.0, 1.0, b_max)


static func _province_land_cache(gd: GameData) -> Dictionary:
	if gd == null:
		return {"by_prov": {}, "by_place": {}, "means": {}}
	var key: int = gd.get_instance_id()
	var wp_src: Variant = (
		gd.file("world_provinces") if (gd.registry != null and gd.registry.has_file("world_provinces")) else null
	)
	_land_mutex.lock()
	var existing: Variant = _land_cache.get(key, null)
	if existing is Dictionary and is_instance_id_valid(key) and is_same(instance_from_id(key), gd):
		var ed: Dictionary = existing as Dictionary
		if is_same(ed.get("src", null), wp_src):
			_land_mutex.unlock()
			return ed
	_land_mutex.unlock()
	var wp: Dictionary = wp_src as Dictionary if wp_src is Dictionary else {}
	var by_prov: Dictionary = {}
	var by_place: Dictionary = {}
	for p in wp.get("provinces", []):
		if not (p is Dictionary):
			continue
		var vid: String = "v%d" % int(p.get("id", 0))
		by_prov[vid] = p
		for q in p.get("places", []):
			if q is Dictionary and q.has("id"):
				by_place[int(q.id)] = p
		if p.get("seat_place") != null:
			by_place[int(p.seat_place)] = p
	var entry: Dictionary = {
		"src": wp_src, "by_prov": by_prov, "by_place": by_place, "means": wp.get("land_element_means", {})
	}
	_land_mutex.lock()
	if _land_cache.size() >= _MAX_LAND_CACHE:
		var dead_ids: Array = []
		for cid in _land_cache:
			if not is_instance_id_valid(int(cid)) or instance_from_id(int(cid)) == null:
				dead_ids.append(cid)
		for cid in dead_ids:
			_land_cache.erase(cid)
		if _land_cache.size() >= _MAX_LAND_CACHE:
			_land_cache.clear()
	_land_cache[key] = entry
	_land_mutex.unlock()
	return entry


## Fated birth (Thiên Định): count, elements, purities, innate rolls, derived rolls, in the
static func roll(gd: GameData, rng: Variant, land: Dictionary = {}) -> LinhCan:
	var cfg: Dictionary = gd.attributes().linh_can
	var lc := LinhCan.new()
	var count: int = _roll_count(cfg, rng.randf())
	var cycle: Array = gd.element_cycle()
	var factors: Dictionary = land_factors(gd, land)
	var even_land: bool = true
	for e in cycle:
		if not is_equal_approx(float(factors.get(e, 1.0)), 1.0):
			even_land = false
			break
	var pool: Array = cycle.duplicate()
	if even_land:
		for i in count:
			var rem: int = pool.size() - i
			var j: int = i + mini(int(floorf(rng.randf() * float(rem))), rem - 1)
			var tmp: Variant = pool[i]
			pool[i] = pool[j]
			pool[j] = tmp
	else:
		for i in count:
			var total_w: float = 0.0
			for k in range(i, pool.size()):
				total_w += float(factors.get(pool[k], 1.0))
			var target: float = rng.randf() * total_w
			var cumulative: float = 0.0
			var j: int = pool.size() - 1
			for k in range(i, pool.size()):
				cumulative += float(factors.get(pool[k], 1.0))
				if target < cumulative:
					j = k
					break
			var tmp: Variant = pool[i]
			pool[i] = pool[j]
			pool[j] = tmp
	var chosen: Array = pool.slice(0, count)
	var shift_per_unit: float = float(cfg.get("land_purity_shift", 6.0))
	for e in cycle:
		if chosen.has(e):
			var raw: float = rng.randfn(float(cfg.purity_mean), float(cfg.purity_sd))
			if not even_land:
				raw += shift_per_unit * (float(factors.get(e, 1.0)) - 1.0)
			lc.elements[e] = purity_from_draw(cfg, raw)
	for def in gd.variant_defs():
		if def.origin == "innate":
			lc._roll_innate(gd, def, cfg, rng, land)
	lc.roll_newly_eligible(gd, rng, land)
	return lc


## Self-made birth (Tự Định): the player's picks stand and nothing is rolled. Every variant
static func self_made(gd: GameData, purities: Dictionary, picks: Array = []) -> LinhCan:
	var cfg: Dictionary = gd.attributes().linh_can
	var lc := LinhCan.new()
	for e in gd.element_cycle():
		if purities.has(e):
			lc.elements[e] = float(purities[e])
	for def in gd.variant_defs():
		var id: String = str(def.id)
		if not lc.qualifies_at_birth(gd, id):
			continue
		lc.rolled.append(id)
		if picks.has(id):
			lc.variants[id] = float(cfg.purity_mean) if def.origin == "innate" else lc.derived_purity(gd, id)
		else:
			lc.declined.append(id)
	lc.recompute_derived(gd)
	return lc


## Why a Self-made choice is invalid, or "" if it is accepted (rule 2).
static func self_made_error(gd: GameData, purities: Dictionary, picks: Array = []) -> String:
	var cfg: Dictionary = gd.attributes().linh_can
	if purities.is_empty():
		return "Pick at least one element."
	var lc := LinhCan.new()
	for e in purities.keys():
		if gd.element(e).is_empty():
			return "Unknown element %s." % e
		var p: float = float(purities[e])
		if p < float(cfg.purity_min) or p > float(cfg.purity_max) or p != floorf(p):
			return "Purity must be a whole number from %d to %d." % [int(cfg.purity_min), int(cfg.purity_max)]
		lc.elements[e] = p
	for id in picks:
		if gd.variant(str(id)).is_empty():
			return "Unknown variant %s." % id
		if not lc.qualifies_at_birth(gd, str(id)):
			return "This root does not qualify for %s." % gd.element_label(str(id))
	return ""


## Purity from one raw normal draw: rounded, then clamped (AC-LC-03).
static func purity_from_draw(cfg: Dictionary, raw: float) -> float:
	return clampf(roundf(raw), float(cfg.purity_min), float(cfg.purity_max))


## True if [param variant_id] can be held by this root at birth.
func qualifies_at_birth(gd: GameData, variant_id: String) -> bool:
	var def: Dictionary = gd.variant(variant_id)
	if def.is_empty():
		return false
	if def.origin == "innate":
		if variant_id == "hu_khong":
			return base_count() <= int(gd.attributes().linh_can.void_max_elements)
		return true
	return requirement_met(gd, variant_id)


## True if a derived variant's required base elements are all owned (false for innate ones).
func requirement_met(gd: GameData, variant_id: String) -> bool:
	var def: Dictionary = gd.variant(variant_id)
	if def.is_empty() or def.origin == "innate":
		return false
	for e in def.requires:
		if not elements.has(e):
			return false
	return true


## Formulas D1: the chance a variant forms at the current purities.
func variant_chance(gd: GameData, variant_id: String) -> float:
	var cfg: Dictionary = gd.attributes().linh_can
	var def: Dictionary = gd.variant(variant_id)
	if def.is_empty():
		return 0.0
	if def.origin == "innate":
		return float(cfg.innate_chance.get(variant_id, 0.0))
	var factor: float = float(cfg.transmutation_factor)
	if def.origin == "convergence":
		factor = float(cfg.chaos_factor) if def.requires.size() > 2 else float(cfg.convergence_factor)
	var chance: float = factor
	for e in def.requires:
		chance *= purity(str(e)) / 100.0
	return minf(chance, 1.0)


## Formulas D2: a derived variant's purity from the current element purities (roads included). A variant
func derived_purity(gd: GameData, variant_id: String) -> float:
	var cfg: Dictionary = gd.attributes().linh_can
	if cfg.get("variant_parents", {}).has(variant_id):
		return maxf(parent_purity(gd, variant_id), 1.0)
	var req: Array = gd.variant(variant_id).get("requires", [])
	if req.is_empty():
		return 0.0
	var product: float = 1.0
	for e in req:
		product *= purity(str(e))
	var mean: float = pow(product, 1.0 / float(req.size()))
	return maxf(roundf(float(cfg.variant_purity_factor) * mean), 1.0)


## A variant's parents' purity (`variant_parents`, roads included): the parent's own for one parent (Ice = Water),
func parent_purity(gd: GameData, variant_id: String) -> float:
	var parents: Array = gd.attributes().linh_can.get("variant_parents", {}).get(variant_id, [])
	if parents.is_empty():
		return 0.0
	if parents.size() == 1:
		return purity(str(parents[0]))
	var product: float = 1.0
	for e in parents:
		product *= purity(str(e))
	return roundf(pow(product, 1.0 / float(parents.size())))


## Rolls every derived variant that has just become eligible, in catalogue order, one
func roll_newly_eligible(gd: GameData, rng: Variant, land: Dictionary = {}) -> Array:
	var formed: Array = []
	for def in gd.variant_defs():
		var id: String = str(def.id)
		if rolled.has(id) or declined.has(id) or not requirement_met(gd, id):
			continue
		rolled.append(id)
		var chance: float = minf(1.0, variant_chance(gd, id) * variant_land_boost(gd, id, land))
		if rng.randf() < chance:
			variants[id] = derived_purity(gd, id)
			formed.append(id)
	recompute_derived(gd)
	return formed


## Mutation Awakening: one more roll for every derived variant that is not owned, not
func awakening_pass(gd: GameData, rng: Variant) -> Array:
	var formed: Array = []
	for def in gd.variant_defs():
		var id: String = str(def.id)
		if variants.has(id) or declined.has(id) or not requirement_met(gd, id):
			continue
		if not rolled.has(id):
			rolled.append(id)
		if rng.randf() < variant_chance(gd, id):
			variants[id] = derived_purity(gd, id)
			formed.append(id)
	return formed


## Recomputes every owned derived variant (after any element purity change). An innate variant
func recompute_derived(gd: GameData) -> void:
	for id in variants.keys():
		if gd.variant(id).get("origin", "") != "innate":
			variants[id] = derived_purity(gd, id)
		else:
			variants[id] = maxf(float(variants[id]), parent_purity(gd, id))


## Formulas E: the stat lines of one owned variant at its current purity, as {stat, value}, at the variant's full purity (roads included). Floors to 0.1 on hundredths, so 0.30 x 51 is 15.3.
func variant_lines(gd: GameData, variant_id: String) -> Array:
	var out: Array = []
	var p: float = purity(variant_id) if variants.has(variant_id) else 0.0
	for fx in gd.variant_effects(variant_id):
		var hundredths: int = int(roundf(float(fx.per_purity) * 100.0))
		out.append({"stat": str(fx.stat), "value": floorf(float(hundredths) * p / 10.0 + 1e-6) / 10.0})
	return out


## Adds a new base element (Linh Căn Quả) at [param purity_value], or at the purity roads already gave it if that is
func add_element(element_id: String, purity_value: float) -> bool:
	if elements.has(element_id):
		return false
	var from_roads: float = float(road.get(element_id, 0.0))
	elements[element_id] = maxf(maxf(purity_value, 1.0) - from_roads, 0.0)
	return true


## Raises an owned base element by [param amount] so that its purity (roads included) goes no higher than
func raise_purity(gd: GameData, element_id: String, amount: float, cap: float = 100.0) -> float:
	if not elements.has(element_id):
		return -1.0
	var gain: float = amount if cap < 0.0 else clampf(cap - purity(element_id), 0.0, amount)
	elements[element_id] = float(elements[element_id]) + gain
	recompute_derived(gd)
	return purity(element_id)


## Adds purity a Đạo Đồ road grants (rule 8a; Đạo Đồ rule 4) to an element or variant, owned or not, with no cap,
func add_road_purity(gd: GameData, id: String, amount: float) -> void:
	road[id] = float(road.get(id, 0.0)) + amount
	recompute_derived(gd)


## The owned base element with the lowest purity, ties in cycle order ("" if none).
func weakest_element(gd: GameData) -> String:
	var best: String = ""
	for e in gd.element_cycle():
		if elements.has(e) and (best == "" or purity(e) < purity(best)):
			best = e
	return best


## True if every owned base element is at the purity ceiling.
func all_at_max() -> bool:
	for e in elements.keys():
		if purity(str(e)) < 100.0:
			return false
	return true


## Purity of a base element or variant: owned purity plus road purity; an unowned id has only its road purity
func purity(id: String) -> float:
	var r: float = float(road.get(id, 0.0))
	if elements.has(id):
		return float(elements[id]) + r
	return float(variants.get(id, 0.0)) + r


## True if the base element or variant is owned.
func has(id: String) -> bool:
	return elements.has(id) or variants.has(id)


## n_base: the number of base elements.
func base_count() -> int:
	return elements.size()


## n_innate: the number of innate variants owned.
func innate_count(gd: GameData) -> int:
	var n: int = 0
	for id in variants.keys():
		if gd.variant(id).get("origin", "") == "innate":
			n += 1
	return n


## n_eff: the curve row. Read by the curve only.
func n_eff(gd: GameData) -> int:
	return mini(int(gd.attributes().linh_can.n_cap), base_count() + innate_count(gd))


## The generating pairs held, as {from, to} element ids in cycle order.
func generating_pairs(gd: GameData) -> Array:
	var out: Array = []
	var cycle: Array = gd.element_cycle()
	for i in cycle.size():
		var a: String = cycle[i]
		var b: String = cycle[(i + 1) % cycle.size()]
		if elements.has(a) and elements.has(b):
			out.append({"from": a, "to": b})
	return out


## Tier name by n_base, such as "Triple root".
func tier_name(gd: GameData) -> String:
	return str(gd.elements_file().tiers.get(str(base_count()), "Mortal"))


## Highest-purity base element id, ties in insertion order ("" if none).
func strongest_element() -> String:
	var best: String = ""
	var best_p: float = -1.0
	for e in elements.keys():
		if purity(str(e)) > best_p:
			best_p = purity(str(e))
			best = e
	return best


## Highest-purity owned base element, ties in generating-cycle order ("" if none; Đạo Đồ rule 3).
func strongest_in_cycle(gd: GameData) -> String:
	var best: String = ""
	for e in gd.element_cycle():
		if elements.has(e) and (best == "" or purity(e) > purity(best)):
			best = e
	return best


## A purity for display: a whole number without decimals, else one decimal (30.5).
static func fmt(p: float) -> String:
	return str(int(roundf(p))) if is_equal_approx(p, roundf(p)) else "%.1f" % p


## Average purity of the given ids (0 if any is missing).
func average_purity(ids: Array) -> float:
	if ids.is_empty():
		return 0.0
	var total: float = 0.0
	for id in ids:
		if not has(id):
			return 0.0
		total += purity(id)
	return total / float(ids.size())


## The root line: tier, elements in cycle order, then owned variants. "(counts as n)"
func describe(gd: GameData) -> String:
	var parts: PackedStringArray = []
	for e in gd.element_cycle():
		if elements.has(e):
			parts.append("%s\u00a0%s" % [gd.element_label(e), fmt(purity(e))])
	var s: String = "%s: %s" % [tier_name(gd), ", ".join(parts)]
	var v: PackedStringArray = []
	for def in gd.variant_defs():
		if variants.has(def.id):
			v.append("%s\u00a0%s" % [gd.element_label(str(def.id)), fmt(purity(str(def.id)))])
	if not v.is_empty():
		s += " + " + ", ".join(v)
	if n_eff(gd) != base_count():
		s += " (counts as\u00a0%d)" % n_eff(gd)
	return s


## Serializable form.
func to_dict() -> Dictionary:
	return {
		"elements": elements.duplicate(),
		"variants": variants.duplicate(),
		"road": road.duplicate(),
		"rolled": rolled.duplicate(),
		"declined": declined.duplicate()
	}


## Restores from [method to_dict] output. Older saves held integer purities and no road purity; both read as floats.
static func from_dict(d: Dictionary) -> LinhCan:
	var lc := LinhCan.new()
	for k in d.get("elements", {}).keys():
		lc.elements[k] = float(d.elements[k])
	for k in d.get("variants", {}).keys():
		lc.variants[k] = float(d.variants[k])
	for k in d.get("road", {}).keys():
		lc.road[k] = float(d.road[k])
	lc.rolled = Array(d.get("rolled", [])).map(func(x): return str(x))
	lc.declined = Array(d.get("declined", [])).map(func(x): return str(x))
	return lc


## Converts a saved root from before the redesign, or one with no rolled set, to the current
static func migrate_record(d: Dictionary, gd: GameData) -> Dictionary:
	if d.has("variants") and d.has("rolled"):
		return d
	var cfg: Dictionary = gd.attributes().linh_can
	var lc := LinhCan.new()
	for k in d.get("elements", {}).keys():
		lc.elements[k] = float(d.elements[k])
	var old: Dictionary = d.get("variants", d.get("bien_di", {}))
	for id in old.keys():
		var def: Dictionary = gd.variant(str(id))
		if def.is_empty():
			continue
		if def.origin == "innate":
			lc.variants[id] = clampf(float(old[id]), float(cfg.purity_min), float(cfg.purity_max))
		else:
			lc.variants[id] = lc.derived_purity(gd, str(id))
	lc.recompute_derived(gd)
	for id in d.get("rolled", []):
		if not gd.variant(str(id)).is_empty():
			lc.rolled.append(str(id))
	for def in gd.variant_defs():
		var id: String = str(def.id)
		var decided: bool = def.origin == "innate" or lc.requirement_met(gd, id)
		if decided and not lc.rolled.has(id):
			lc.rolled.append(id)
	return lc.to_dict()


func _roll_innate(gd: GameData, def: Dictionary, cfg: Dictionary, rng: Variant, land: Dictionary = {}) -> void:
	var id: String = str(def.id)
	if not qualifies_at_birth(gd, id):
		return
	rolled.append(id)
	var chance: float = minf(1.0, variant_chance(gd, id) * variant_land_boost(gd, id, land))
	var hit: bool = (
		RngUtils.chance(rng as RandomNumberGenerator, chance)
		if rng is RandomNumberGenerator
		else (not is_nan(chance) and chance > 0.0 and (chance >= 1.0 or rng.randf() < chance))
	)
	if hit:
		variants[id] = purity_from_draw(cfg, rng.randfn(float(cfg.purity_mean), float(cfg.purity_sd)))


## Smallest n with u x sum(w) below the cumulative weight of n (half-open intervals).
static func _roll_count(cfg: Dictionary, u: float) -> int:
	var weights: Dictionary = cfg.count_weights
	var total: float = 0.0
	for k in weights.keys():
		total += float(weights[k])
	var target: float = u * total
	var cumulative: float = 0.0
	for n in range(1, weights.size() + 1):
		cumulative += float(weights[str(n)])
		if target < cumulative:
			return n
	return weights.size()
