class_name TradeGoods
extends RefCounted

## Trade Goods (design/gdd/trade-goods.md rules 7-9, 8a; Formulas B, C, D): the named goods inside a market's class
## pools. A raw good's class is its kind and rarity band ([method class_of]: band = ceil(rarity / 2)); each class pool
## carries a composition (each good's value), updated each season by Formula B ([method compose]); a good's shop price
## is its class's local price times its scarcity factor (Formula D, [method scarcity]); a good made by 3 or fewer regions
## is a specialty (Formula C, [method specialties]). Pure functions over plain dictionaries; [WorldEconomy] keeps the
## state. Values are economy.json's [code]goods[/code] block.

const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")

static var _unit_val_cache: Dictionary = {}  # gd_id -> {good_id: float}
static var _cmp_xpre := PackedFloat64Array()
static var _cmp_x := PackedFloat64Array()
static var _cmp_v := PackedFloat64Array()
static var _cmp_inf := PackedFloat64Array()
static var _cmp_imp := PackedFloat64Array()
static var _cmp_sh := PackedByteArray()
static var _sc_rv := PackedFloat64Array()
static var _sc_pos := PackedByteArray()


## The rarity band of a rarity (rule 8a): 1-2 -> 1, 3-4 -> 2, 5-6 -> 3.
static func band_of(rarity: int) -> int:
	return int(ceil(maxf(1.0, float(rarity)) / 2.0))


## The raw class id of a good: its kind and band ("herb2"). [param kind] from [method WorldEconomy.kind_of].
static func class_of(gd: GameData, good_id: String, kind: String) -> String:
	var h: Dictionary = gd.herb(good_id)
	var r: int = int(h.get("rarity", 1)) if not h.is_empty() else int(gd.material(good_id).get("rarity", 1))
	return "%s%d" % [kind, band_of(r)]


## Trade Goods Formula E amendment (talismans.md Rule 9, AC-TL-16): maps a normal talisman's tier (`0..4`)
## strictly to crafted class `"talisman1"`..`"talisman4"` (`min(4, tier + 1)`), so Tier 3 and Tier 4
## both map to `"talisman4"` (never undefined `"talisman5"`).
static func talisman_class_of(tier: int) -> String:
	return "talisman%d" % clampi(tier + 1, 1, 4)


## Trade Goods Formula I (`trade-goods.md:546-548` verbatim): resolves the inherited `origin_market`
## of a crafted good from its consumed [param inputs] as held (`V_i * q_i`, including held herb potency).
## Each element of [param inputs] is a Dictionary carrying `{val | (value, qty), origin_market | origin}`.
## Exact ties on `argmax_i (V_i * q_i)` resolve verbatim:
## 1. tied inputs sharing one non-empty `origin_market` -> that shared origin;
## 2. differing origins or any untagged tied input -> [param current_market] (if non-empty);
## 3. marketless region (`current_market == ""`) -> lexicographically smallest non-empty `origin_market` among tied inputs.
static func crafted_origin(inputs: Array, current_market: String = "") -> String:
	var best_v: float = -1.0
	var vals := PackedFloat64Array()
	var origins := PackedStringArray()
	for raw in inputs:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw as Dictionary
		var v: float = float(d["val"]) if d.has("val") else (float(d.get("value", 0.0)) * float(d.get("qty", 1.0)))
		if v <= 0.0:
			continue
		vals.append(v)
		origins.append(str(d.get("origin_market", d.get("origin", ""))))
		if v > best_v:
			best_v = v
	if vals.is_empty() or best_v <= 0.0:
		return current_market
	var tied_origins: Array[String] = []
	var has_untagged: bool = false
	for i in vals.size():
		if absf(vals[i] - best_v) > 1e-9:
			continue
		var om: String = origins[i]
		if om == "":
			has_untagged = true
		elif not tied_origins.has(om):
			tied_origins.append(om)
	if not has_untagged and tied_origins.size() == 1:
		return tied_origins[0]
	if current_market != "":
		return current_market
	if not tied_origins.is_empty():
		tied_origins.sort()
		return tied_origins[0]
	return ""


## Returns a cached `{good_id: float}` map for all catalogued herbs and materials in [param gd].
static func unit_value_map(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var sub: Variant = _unit_val_cache.get(gid)
	if sub is Dictionary and (sub as Dictionary).has("__full__"):
		return sub as Dictionary
	var m: Dictionary = sub as Dictionary if sub is Dictionary else {}
	for h in gd.file("items_herbs").get("herbs", []):
		m[str(h.id)] = maxf(1.0, float(h.get("base_value", 1)))
	for mat in gd.materials():
		var mid: String = str(mat.id)
		if not m.has(mid):
			m[mid] = maxf(1.0, float(mat.get("base_value", 1)))
	m["__full__"] = 1.0
	_unit_val_cache[gid] = m
	return m


## A good's unit value V_g (Item Database rule 9): a herb's base value, a material's template value.
static func unit_value(gd: GameData, good_id: String) -> float:
	var gid: int = gd.get_instance_id()
	var sub: Variant = _unit_val_cache.get(gid)
	if sub == null:
		sub = {}
		_unit_val_cache[gid] = sub
	var hit: Variant = (sub as Dictionary).get(good_id)
	if hit != null:
		return float(hit)
	var h: Dictionary = gd.herb(good_id)
	var v: float = (
		maxf(1.0, float(h.get("base_value", 1)))
		if not h.is_empty()
		else maxf(1.0, float(gd.material(good_id).get("base_value", 1)))
	)
	(sub as Dictionary)[good_id] = v
	return v


static func _dict_keys_subset_of(src: Dictionary, pool: Dictionary) -> bool:
	for g in src:
		if not pool.has(g):
			return false
	return true


static func _resolve_compose_keys(
	pool: Dictionary, own: Dictionary, imports: Dictionary, sold: Dictionary, bought: Dictionary, cached_keys: Variant
) -> Array:
	var has_sold: bool = not sold.is_empty()
	var has_imports: bool = not imports.is_empty()
	var has_bought: bool = not bought.is_empty()
	var subset_ok: bool = (
		not has_sold
		and not pool.is_empty()
		and _dict_keys_subset_of(own, pool)
		and (not has_imports or _dict_keys_subset_of(imports, pool))
		and (not has_bought or _dict_keys_subset_of(bought, pool))
	)
	if subset_ok and cached_keys is Array:
		var ck_arr: Array = cached_keys as Array
		if not ck_arr.is_empty() and ck_arr.size() == pool.size():
			var all_in: bool = true
			for g in ck_arr:
				if not pool.has(g):
					all_in = false
					break
			if all_in:
				return [ck_arr, true]
	var goods: Array
	if subset_ok:
		goods = pool.keys()
	else:
		var seen: Dictionary = {}
		for d in [pool, own, imports, sold, bought]:
			for g in d as Dictionary:
				seen[g] = true
		goods = seen.keys()
	var n: int = goods.size()
	if n > 1:
		for i in range(1, n):
			if str(goods[i - 1]) > str(goods[i]):
				goods.sort()
				break
	return [goods, false]


static func _update_cached_keys(cached_keys: Variant, use_cached: bool, dropped_any: bool, out: Dictionary) -> void:
	if cached_keys is Array and (not use_cached or dropped_any):
		var ck_out: Array = cached_keys as Array
		ck_out.clear()
		for g_ok in out:
			ck_out.append(g_ok)


static func _compose_native(
	dust: float,
	pool: Dictionary,
	own: Dictionary,
	imports: Dictionary,
	sold: Dictionary,
	bought: Dictionary,
	draw: float,
	exports: float,
	v: Dictionary,
	need_ex: bool,
	cached_keys: Variant
) -> Dictionary:
	var key_res: Array = _resolve_compose_keys(pool, own, imports, sold, bought, cached_keys)
	var goods: Array = key_res[0] as Array
	var use_cached: bool = bool(key_res[1])
	var n: int = goods.size()
	if n == 0:
		if cached_keys is Array:
			(cached_keys as Array).clear()
		return {"pool": {}, "shelved": 0.0, "total": 0.0, "ex": {}}
	var has_imports: bool = not imports.is_empty()
	var has_sold: bool = not sold.is_empty()
	var has_bought: bool = not bought.is_empty()
	var pool_in := PackedFloat64Array()
	pool_in.resize(n)
	var own_in := PackedFloat64Array()
	own_in.resize(n)
	var uval_in := PackedFloat64Array()
	uval_in.resize(n)
	var imp_in := PackedFloat64Array()
	if has_imports:
		imp_in.resize(n)
	var sold_in := PackedFloat64Array()
	if has_sold:
		sold_in.resize(n)
	var bought_in := PackedFloat64Array()
	if has_bought:
		bought_in.resize(n)
	for i in n:
		var g: Variant = goods[i]
		pool_in[i] = float(pool.get(g, 0.0))
		own_in[i] = float(own.get(g, 0.0))
		uval_in[i] = float(v.get(g, 1.0))
		if has_imports:
			imp_in[i] = float(imports.get(g, 0.0))
		if has_sold:
			sold_in[i] = float(sold.get(g, 0.0))
		if has_bought:
			var bv: float = float(bought.get(g, 0.0))
			if bv < 0.0:
				return {}
			bought_in[i] = bv
	var res: Dictionary = _WorldSimBackend.step_trade_compose(
		pool_in, own_in, imp_in, sold_in, bought_in, uval_in, draw, exports, dust, need_ex
	)
	if res.is_empty():
		return {}
	var res_pool: PackedFloat64Array = res.pool
	var out := {}
	var dropped_any: bool = false
	for i in n:
		var pv: float = res_pool[i]
		if pv > 0.0:
			out[goods[i]] = pv
		else:
			dropped_any = true
	var ex := {}
	if need_ex:
		var res_ex: PackedFloat64Array = res.ex
		for i in n:
			ex[goods[i]] = res_ex[i]
	_update_cached_keys(cached_keys, use_cached, dropped_any, out)
	return {"pool": out, "shelved": float(res.shelved), "total": float(res.total), "ex": ex}


## Updates a class pool dictionary after production, trade flows, and dust clearing, returning `{pool, shelved, total, ex}`.
static func compose(
	cfg: Dictionary,
	pool: Dictionary,
	own: Dictionary,
	imports: Dictionary,
	sold: Dictionary,
	bought: Dictionary,
	draw: float,
	exports: float,
	v: Dictionary,
	need_ex: bool = true,
	cached_keys: Variant = null
) -> Dictionary:
	var dust: float = float(cfg.goods.dust)
	if _WorldSimBackend.is_native_available():
		var native_out: Dictionary = _compose_native(
			dust, pool, own, imports, sold, bought, draw, exports, v, need_ex, cached_keys
		)
		if not native_out.is_empty():
			return native_out
	var key_res: Array = _resolve_compose_keys(pool, own, imports, sold, bought, cached_keys)
	var goods: Array = key_res[0] as Array
	var use_cached: bool = bool(key_res[1])
	var n: int = goods.size()
	if n == 0:
		if cached_keys is Array:
			(cached_keys as Array).clear()
		return {"pool": {}, "shelved": 0.0, "total": 0.0, "ex": {}}
	var has_sold: bool = not sold.is_empty()
	var has_bought: bool = not bought.is_empty()
	var has_imports: bool = not imports.is_empty()
	var cmp_xpre: PackedFloat64Array = _cmp_xpre
	_cmp_xpre = PackedFloat64Array()
	var cmp_x: PackedFloat64Array = _cmp_x
	_cmp_x = PackedFloat64Array()
	var cmp_v: PackedFloat64Array = _cmp_v
	_cmp_v = PackedFloat64Array()
	var cmp_inf: PackedFloat64Array = _cmp_inf
	_cmp_inf = PackedFloat64Array()
	var cmp_imp: PackedFloat64Array = _cmp_imp
	_cmp_imp = PackedFloat64Array()
	var cmp_sh: PackedByteArray = _cmp_sh
	_cmp_sh = PackedByteArray()
	if cmp_xpre.size() < n:
		cmp_xpre.resize(n)
		cmp_x.resize(n)
		cmp_v.resize(n)
		cmp_inf.resize(n)
		cmp_imp.resize(n)
		cmp_sh.resize(n)
	var sh_pre: float = 0.0
	for i in n:
		var g: Variant = goods[i]
		var pv: float = float(pool.get(g, 0.0))
		var ov: float = float(own.get(g, 0.0))
		var sv: float = float(sold.get(g, 0.0)) if has_sold else 0.0
		var iv: float = float(imports.get(g, 0.0)) if has_imports else 0.0
		var uv: float = float(v.get(g, 1.0))
		var vg: float = pv + ov + sv
		var xp: float = maxf(0.0, vg - minf(float(bought.get(g, 0.0)), vg)) if has_bought else maxf(0.0, vg)
		cmp_xpre[i] = xp
		cmp_v[i] = uv
		cmp_inf[i] = ov + iv + sv
		cmp_imp[i] = iv
		if pv >= uv:
			cmp_sh[i] = 1
			sh_pre += xp
		else:
			cmp_sh[i] = 0
	var ex := {}
	var sh_x: float = 0.0
	if not need_ex and exports == 0.0:
		for i in n:
			var xi: float = cmp_xpre[i] + cmp_imp[i] if has_imports else cmp_xpre[i]
			cmp_x[i] = xi
			if cmp_sh[i] == 1 and xi > 0.0:
				sh_x += xi
	else:
		var inv_sh_pre: float = 1.0 / sh_pre if sh_pre > 0.0 else 0.0
		for i in n:
			var ex_i: float = cmp_xpre[i] * inv_sh_pre if cmp_sh[i] == 1 and sh_pre > 0.0 else 0.0
			if need_ex:
				ex[goods[i]] = ex_i
			var xi: float = cmp_xpre[i] + cmp_imp[i] - exports * ex_i
			cmp_x[i] = xi
			if cmp_sh[i] == 1 and xi > 0.0:
				sh_x += xi
	var take_ratio: float = minf(maxf(0.0, draw - exports), sh_x) / sh_x if sh_x > 0.0 else 0.0
	var out := {}
	var stock_sh: float = 0.0
	var stock_tot: float = 0.0
	var dropped_any: bool = false
	for i in n:
		var e: float = cmp_x[i]
		if cmp_sh[i] == 1 and sh_x > 0.0 and e > 0.0:
			e -= e * take_ratio
		if e <= 0.0 or (cmp_inf[i] <= 0.0 and e < dust * cmp_v[i]):
			dropped_any = true
			continue
		out[goods[i]] = e
		stock_tot += e
		if e >= cmp_v[i]:
			stock_sh += e
	_cmp_xpre = cmp_xpre
	_cmp_x = cmp_x
	_cmp_v = cmp_v
	_cmp_inf = cmp_inf
	_cmp_imp = cmp_imp
	_cmp_sh = cmp_sh
	_update_cached_keys(cached_keys, use_cached, dropped_any, out)
	return {"pool": out, "shelved": stock_sh, "total": stock_tot, "ex": ex}


## Formula D: each good's scarcity factor in a class pool [param pool] {good: X'} against the world shares
## [param wsh] {good: share of the world's class pool}, normalised so the shelved goods' share-weighted mean is 1.
## [param v] {good: V_g}. Returns {good: sf}; a good absent here (and nothing to normalise against) takes the raw limit.
static func scarcity(
	cfg: Dictionary,
	pool: Dictionary,
	wsh: Dictionary,
	v: Dictionary,
	total_opt: float = -1.0,
	stock_sh_opt: float = -1.0
) -> Dictionary:
	var gcfg: Dictionary = cfg.goods
	var sigma: float = float(gcfg.sigma)
	var neg_eta: float = -float(gcfg.eta)
	var wmin: float = float(gcfg.wsh_min)
	var one_plus_sigma: float = 1.0 + sigma
	var total: float = total_opt
	var stock_sh: float = stock_sh_opt
	if total < 0.0 or stock_sh < 0.0:
		total = 0.0
		stock_sh = 0.0
		for g in pool:
			var pv: float = float(pool[g])
			total += pv
			if pv >= float(v.get(g, 1.0)):
				stock_sh += pv
	var inv_tot: float = 1.0 / total if total > 0.0 else 0.0
	var inv_sh: float = 1.0 / stock_sh if stock_sh > 0.0 else 0.0
	var n_w: int = wsh.size()
	if _sc_rv.size() < n_w:
		_sc_rv.resize(n_w)
		_sc_pos.resize(n_w)
	var g_keys: Array = wsh.keys()
	var mean: float = 0.0
	for i in n_w:
		var g: Variant = g_keys[i]
		var wg: float = float(wsh[g])
		var w: float = wg if wg >= wmin else wmin
		var pv: float = float(pool.get(g, 0.0))
		var rv: float = pow((pv * inv_tot + sigma * w) / (one_plus_sigma * w), neg_eta)
		_sc_rv[i] = rv
		_sc_pos[i] = 1 if wg > 0.0 else 0
		if stock_sh > 0.0 and pv > 0.0 and pv >= float(v.get(g, 1.0)):
			mean += pv * inv_sh * rv
	var raw := {}
	if stock_sh <= 0.0 or mean <= 0.0:
		for i in n_w:
			raw[g_keys[i]] = _sc_rv[i]
		return raw
	var inv_mean: float = 1.0 / mean
	for i in n_w:
		raw[g_keys[i]] = _sc_rv[i] * inv_mean if _sc_pos[i] == 1 else _sc_rv[i]
	return raw


## Formula C: the specialties among [param by_region] {region: {good: value}}: goods 1 to N_spec regions make at
## max(V_g / 16, θ_s · the top region's output) or more. Returns {good: [regions]}.
static func specialties(cfg: Dictionary, by_region: Dictionary, v: Dictionary) -> Dictionary:
	var theta: float = float(cfg.goods.theta_s)
	var n_spec: int = int(cfg.goods.n_spec)
	var top := {}
	for r in by_region:
		for g in by_region[r]:
			top[g] = maxf(float(top.get(g, 0.0)), float(by_region[r][g]))
	var out := {}
	for g in top:
		var bar: float = maxf(float(v.get(g, 1.0)) / 16.0, theta * float(top[g]))
		var rs: Array = []
		for r in by_region:
			var val: float = float(by_region[r].get(g, 0.0))
			if val >= bar and val > 0.0:
				rs.append(r)
		rs.sort()
		if rs.size() >= 1 and rs.size() <= n_spec:
			out[g] = rs
	return out
