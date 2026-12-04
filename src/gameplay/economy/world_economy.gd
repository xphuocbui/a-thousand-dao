class_name WorldEconomy
extends RefCounted

## The seasonal market tick of Regional Economy & Trade (design/gdd/regional-economy-trade.md rules 1-11, 19-20;
## Formulas A-E, L1): one market per great sect over the regions it holds; each season it reads the map's production
## contract (the regions' [code]production_value[/code]), works out access, supply, demand, stock and the price of each
## raw class, and writes each region's local price back as the [code]price_index[/code] Travel & Map's demand factor
## reads. The formulas are [EconomyRules]'; this class keeps the state, in the World DB's [code]markets[/code] table
## (one record per market, id [code]mk:<sect id>[/code]), so a saved world resumes the same.
##
## A raw class is a kind and rarity band (Trade Goods rule 8a: herb 1-3, ore 1-2, beast 1-2, special 1-2, from the goods
## that exist), taking its kind's parameters; goods map to kinds by the herb list and map_resources.json's
## resource_kind. Each class pool carries its composition (Trade Goods Formula B: each good's value), and price, cover
## and flows read the shelved part. A kind's demand is split over its bands by their season-0 world supply shares
## (bs). Each region's price_index holds its local price by class and, for Travel & Map's demand factor and the
## baskets, by kind (the value-weighted mean of the kind's classes). The sects' spending and the crafted classes join
## later steps of the plan (production/plans/world-economy.md).
##
## Usage:
## [codeblock]
## WorldEconomy.build(gd, db)     # once, at world generation: markets, d_scale calibration, starting stock
## WorldEconomy.season(gd, db)    # each season, after MapProduction.season
## [/codeblock]

const TABLE := "markets"
const FILE := "economy"


## The kind (raw class) of good [param good_id].
static func kind_of(gd: GameData, good_id: String) -> String:
	var gid: int = gd.get_instance_id()
	var sub: Variant = _kind_cache.get(gid)
	if sub == null:
		sub = {}
		_kind_cache[gid] = sub
	var hit: Variant = (sub as Dictionary).get(good_id)
	if hit != null:
		return str(hit)
	var k: String = "herb" if not gd.herb(good_id).is_empty() else str(gd.file(MapProduction.DATA_FILE).get("resource_kind", {}).get(good_id, "ore"))
	(sub as Dictionary)[good_id] = k
	return k


## The raw class of good [param good_id] (Trade Goods rule 8a).
static func class_of(gd: GameData, good_id: String) -> String:
	var gid: int = gd.get_instance_id()
	var sub: Variant = _class_cache.get(gid)
	if sub == null:
		sub = {}
		_class_cache[gid] = sub
	var hit: Variant = (sub as Dictionary).get(good_id)
	if hit != null:
		return str(hit)
	var c: String = TradeGoods.class_of(gd, good_id, kind_of(gd, good_id))
	(sub as Dictionary)[good_id] = c
	return c


static func _zero_heads(n: int) -> Array:
	var out: Array = []
	out.resize(maxi(0, n))
	out.fill(0)
	return out
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")

static var _kind_cache: Dictionary = {}
static var _class_cache: Dictionary = {}
static var _native_econ_meta_cache: Dictionary = {}  # gd_id -> static dense topology bundle for step_economy_markets
static var _ne_mc_p_old := PackedFloat64Array()
static var _ne_mc_cover_old := PackedFloat64Array()
static var _ne_mc_stock_sh_old := PackedFloat64Array()
static var _ne_mc_d_min := PackedFloat64Array()
static var _ne_mc_bs := PackedFloat64Array()
static var _ne_mc_d_scale := PackedFloat64Array()
static var _ne_mc_s_pre := PackedFloat64Array()
static var _ne_mc_s_sh := PackedFloat64Array()
static var _ne_mc_d := PackedFloat64Array()
static var _ne_mc_craft_in := PackedFloat64Array()
static var _ne_mc_imp := PackedFloat64Array()
static var _ne_mc_exp := PackedFloat64Array()
static var _ne_mc_x_tot := PackedFloat64Array()
static var _ne_mg_pool_old := PackedFloat64Array()
static var _ne_mg_own := PackedFloat64Array()
static var _ne_mg_imp_g := PackedFloat64Array()
static var _ne_mg_bought := PackedFloat64Array()
static var _ne_prev_wsh := PackedFloat64Array()
static var _ne_prev_wsh_pres := PackedByteArray()
static var _ne_prev_wsh_ne := PackedByteArray()
static var _ne_reg_market := PackedInt32Array()
static var _ne_reg_acc := PackedFloat64Array()
static var _ne_reg_val_rc := PackedFloat64Array()
static var _ne_reg_need_rk := PackedFloat64Array()
static var _ne_reg_has_trades := PackedByteArray()
static var _ne_m_heads := PackedInt32Array()
static var _ne_m_fill := PackedFloat64Array()
static var _ne_m_mil_spend := PackedFloat64Array()
static var _ne_mcc_p_old := PackedFloat64Array()
static var _ne_mcc_cover_old := PackedFloat64Array()
static var _ne_mcc_stock_old := PackedFloat64Array()
static var _ne_mcc_d_min := PackedFloat64Array()
static var _ne_mcc_out := PackedFloat64Array()
static var _ne_mcc_plan_old := PackedFloat64Array()
static var _ne_mcc_plan_ref_old := PackedFloat64Array()
static var _ne_mcc_fill_now := PackedFloat64Array()
static var _region_neighbours_cache: Dictionary = {}  # gd_id -> {"src": Dictionary, "adj": {int cid: PackedInt32Array}}
static var _wset_cache: Dictionary = {}          # db_id -> {region_id: float}
static var _wset_places_cache: Dictionary = {}   # db_id -> [count_places, [[p, rid, fallback_w]]]
static var _provs_by_reg_cache: Dictionary = {}  # db_id -> {region_id: [province records]}
static var _place_region_cache: Dictionary = {}  # db_id -> [count_places, {place_id: region_id}]
static var _markets_cache: Dictionary = {}       # db_id -> [count_table, [sorted market recs]]
static var _sync_cache: Dictionary = {}          # db_id -> [count_table, [[r_rec, prev_holder]], [great_sect_recs]]
static var _compose_keys_cache: Dictionary = {}  # db_id -> {mid: {cid: [sorted good keys]}}
static var _in_k_floors := PackedFloat64Array()
static var _in_fill_k := PackedFloat64Array()
static var _in_cls_mask := PackedByteArray()
static var _in_rg_flat := PackedFloat64Array()
static var _in_reached_c := PackedFloat64Array()
static var _in_val_c := PackedFloat64Array()
static var _sh_keys := PackedStringArray()
static var _sh_xp := PackedFloat64Array()
static var _lp_ci_cid := PackedStringArray()
static var _lp_ci_kidx := PackedInt32Array()
static var _lp_ci_p := PackedFloat64Array()
static var _lp_ci_inv_rho := PackedFloat64Array()
static var _lp_ci_bs := PackedFloat64Array()
static var _lp_ci_negeps := PackedFloat64Array()
static var _lp_ci_w := PackedFloat64Array()
static var _lp_ci_plo := PackedFloat64Array()
static var _lp_ci_phi := PackedFloat64Array()
static var _lp_k_names := PackedStringArray()
static var _lp_kw_num := PackedFloat64Array()
static var _lp_kw_den := PackedFloat64Array()
static var _lp_need_k := PackedFloat64Array()


## Invalidates the cached per-WorldDB regional settlement-weight (`W_set`) map for [param db].
static func invalidate_wset(db: WorldDB) -> void:
	_wset_cache.erase(db.get_instance_id())


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_wset_cache.erase(db_id)
	_wset_places_cache.erase(db_id)
	_provs_by_reg_cache.erase(db_id)
	_place_region_cache.erase(db_id)
	_markets_cache.erase(db_id)
	_sync_cache.erase(db_id)
	_compose_keys_cache.erase(db_id)


## Returns cached `{place_id: region_id}` map for [param db] (rebuilt only if place count changes).
static func place_region_map(db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var n_pl: int = db.count("places")
	var hit: Variant = _place_region_cache.get(db_id)
	if hit is Array and int((hit as Array)[0]) == n_pl:
		return (hit as Array)[1] as Dictionary
	var m: Dictionary = {}
	for pl in db.all("places"):
		m[str(pl.id)] = str(pl.get("region_id", ""))
	_place_region_cache[db_id] = [n_pl, m]
	return m


static func _class_map_for(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var sub: Variant = _class_cache.get(gid)
	if sub == null:
		sub = {}
		_class_cache[gid] = sub
	return sub as Dictionary


## The kind a class id belongs to ("herb2" -> "herb").
static func kind_of_class(cid: String) -> String:
	return cid.rstrip("0123456789")


## The raw classes that exist: each kind's bands that hold a catalogued good (herbs, and materials whose resource kind
## is listed), in kind order then band.
static func class_ids(gd: GameData) -> Array:
	var cfg: Dictionary = gd.file(FILE)
	var seen := {}
	for h in gd.file("items_herbs").get("herbs", []):
		seen[TradeGoods.class_of(gd, str(h.id), "herb")] = true
	var rk: Dictionary = gd.file(MapProduction.DATA_FILE).get("resource_kind", {})
	for m in gd.materials():
		var k: String = str(rk.get(str(m.id), ""))
		if k == "" and str(m.id) in gd.file(MapProduction.DATA_FILE).get("ore_by_element", {}).values():
			k = "ore"
		if k == "" and str(m.id) == "tu_kim_sa":
			k = "ore"
		if k != "" and k != "linh_thach":
			seen[TradeGoods.class_of(gd, str(m.id), k)] = true
	var out: Array = []
	for k in cfg.classes.order:
		for b in [1, 2, 3]:
			if seen.has("%s%d" % [k, b]):
				out.append("%s%d" % [k, b])
	return out


## The market id of a sect id.
static func market_id(sect_id: String) -> String:
	return "mk:%s" % sect_id


## The market a region belongs to ("" when its holder is no active great sect).
static func market_of_region(db: WorldDB, region: Dictionary) -> String:
	var s: Dictionary = db.get_record("sects", str(region.get("holder", "")))
	if s.is_empty() or str(s.get("kind", "")) != "great" or str(s.get("status", "")) != "active":
		return ""
	return market_id(str(s.id))


## Creates the markets (rule 1), works out each region's distance to its market's hub, and calibrates each class's
## demand scale and starting stock so the no-shock world is at rest at P = 1 (Formula C's calibration, Formula D's
## starting stock).
static func build(gd: GameData, db: WorldDB, grid: TravelGrid = null) -> void:
	var cids: Array = class_ids(gd)
	for s in db.find("sects", func(x): return str(x.get("kind", "")) == "great" and str(x.get("status", "")) == "active"):
		var hub: Dictionary = db.get_record("places", str(s.get("hq_place_id", "")))
		var classes := {}
		for cid in cids:
			classes[cid] = {"kind": kind_of_class(cid), "p": 1.0, "stock": 0.0, "stock_sh": 0.0, "pool": {}, "s": 0.0, "d": 0.0,
				"cover": 0.0, "short": 0.0, "d_scale": 1.0, "d_min": 1.0, "bs": 1.0}
		db.put(TABLE, {"id": market_id(str(s.id)), "sect_id": str(s.id), "hub_place_id": str(hub.get("id", "")),
			"hub_tile": hub.get("tile", [0, 0]), "classes": classes, "regions": {}, "fill": [1.0, 1.0, 1.0, 1.0, 1.0],
			"player": {}, "season": 0})
	for r in db.all("regions"):
		var mid: String = market_of_region(db, r)
		if mid == "":
			continue
		var m: Dictionary = db.get_record(TABLE, mid)
		m.regions[str(r.id)] = {"d": _hub_distance(r, m, grid), "p_loc": {}}
	for m in _sorted_markets(db):
		Market.resolve_primary_market_place(gd, db, m, true)
	_build_links(gd, db, grid)
	_calibrate(gd, db)
	_world_shares(db)
	snapshot_pool_starts(db)


## Snapshots each market's current commons-pool balance into `m["pool_start_of_season"]`
## (market.md Rule 10 Ch. 2A, Formula F6, AC-MK-12b). Called strictly after both
## `WorldBuilder._step_money()` and `WorldEconomy.build()`, and at the end of `WorldMoney.season()`.
static func snapshot_pool_starts(db: WorldDB, money: MoneyLedger = null, markets: Array = []) -> void:
	var ms: Array = markets if not markets.is_empty() else _sorted_markets(db)
	for m in ms:
		var pool_id: String = "pool:%s" % str(m.sect_id)
		var bal: float = 0.0
		if money != null:
			bal = money.balance(pool_id)
		elif db.has_record(MoneyLedger.TABLE, pool_id):
			bal = float(db.get_record(MoneyLedger.TABLE, pool_id).get("balance", 0.0))
		m["pool_start_of_season"] = bal


# Static continent region-neighbour adjacency cached per GameData (avoids re-duplicating world_continent.json).
static func _region_neighbours_for(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var cont_src: Dictionary = gd.file(ContinentData.DATA_FILE)
	var hit: Variant = _region_neighbours_cache.get(gid, null)
	if hit is Dictionary and is_same(instance_from_id(gid), gd):
		var hd: Dictionary = hit as Dictionary
		if is_same(hd.src, cont_src):
			return hd.adj as Dictionary
	var adj: Dictionary = {}
	var raw_regions: Variant = cont_src.get("regions", null)
	if raw_regions is Array:
		for r in raw_regions as Array:
			if not (r is Dictionary):
				continue
			var rd: Dictionary = r as Dictionary
			if not rd.has("id"):
				continue
			var cid: int = int(rd["id"])
			var raw_nbs: Variant = rd.get("neighbours", null)
			var nbs := PackedInt32Array()
			if raw_nbs is Array:
				var nb_arr: Array = raw_nbs as Array
				nbs.resize(nb_arr.size())
				var ni: int = 0
				for nb in nb_arr:
					if nb is Dictionary and (nb as Dictionary).has("region"):
						nbs[ni] = int((nb as Dictionary)["region"])
						ni += 1
				if ni < nbs.size():
					nbs.resize(ni)
			adj[cid] = nbs
	if _region_neighbours_cache.size() >= 16:
		var dead: Array = []
		for k in _region_neighbours_cache:
			if instance_from_id(int(k)) == null:
				dead.append(k)
		for k in dead:
			_region_neighbours_cache.erase(k)
		if _region_neighbours_cache.size() >= 16:
			_region_neighbours_cache.clear()
	_region_neighbours_cache[gid] = {"src": cont_src, "adj": adj}
	return adj


# Rule 12's candidate links, once: markets whose territories border (a road link, hub to hub by the ground path) and,
# where they do not, markets that both hold a teleport array in their territory (an array link). Eligibility (Trade,
# Openness, war) is read each season by [method links].
static func _build_links(gd: GameData, db: WorldDB, grid: TravelGrid) -> void:
	var reg_neighbors: Dictionary = _region_neighbours_for(gd)
	var markets: Array = _sorted_markets(db)
	var cid_market := {}
	var arrays := {}
	for m in markets:
		for rid in m.regions:
			cid_market[int(db.get_record("regions", rid).get("continent_id", -1))] = str(m.id)
	for p in db.all("places"):
		if bool(p.get("array", false)):
			var mid: String = market_of_region(db, db.get_record("regions", str(p.get("region_id", ""))))
			if mid != "":
				arrays[mid] = true
	var border := {}
	for cid in reg_neighbors:
		var a: String = str(cid_market.get(int(cid), ""))
		if a == "":
			continue
		var nbs: PackedInt32Array = reg_neighbors[cid]
		for nb_cid in nbs:
			var b: String = str(cid_market.get(nb_cid, ""))
			if b != "" and a != b:
				border["%s|%s" % ([a, b] if a < b else [b, a])] = true
	var out: Array = []
	for i in markets.size():
		for j in range(i + 1, markets.size()):
			var a: Dictionary = markets[i]
			var b: Dictionary = markets[j]
			var key: String = "%s|%s" % [a.id, b.id]
			var road: bool = border.has(key)
			if not road and not (arrays.has(str(a.id)) and arrays.has(str(b.id))):
				continue
			var d: float = _hub_distance({"centre_tile": a.hub_tile}, b, grid)
			out.append({"a": str(a.id), "b": str(b.id), "d": d, "array": not road, "flow_ab": 0.0, "flow_ba": 0.0})
	db.put(TABLE, {"id": "mk_links", "links": out})


# Formula A's d_r: tiles along the ground path from the region's centre to the hub (straight-line when no path).
static func _hub_distance(region: Dictionary, market: Dictionary, grid: TravelGrid) -> float:
	var a := Vector2i(int(region.centre_tile[0]), int(region.centre_tile[1]))
	var b := Vector2i(int(market.hub_tile[0]), int(market.hub_tile[1]))
	if grid != null:
		var steps: int = grid.ground_step_distance(a, b)
		if steps >= 0:
			return float(steps)
	return Vector2(a).distance_to(Vector2(b))


## Lightweight market topology index when caller already has [param heads_by_region] (zero 5,000-person scan).
static func build_market_index(db: WorldDB, heads_by_region: Dictionary, sect_realm_counts: Dictionary = {}, markets: Array = []) -> Dictionary:
	if markets.is_empty():
		markets = _sorted_markets(db)
	var region_market := {}
	var region_msect := {}
	for m in markets:
		var mid: String = str(m.id)
		var msid: String = str(m.sect_id)
		for rid in m.regions:
			region_market[rid] = mid
			region_msect[rid] = msid
	return {
		"markets": markets,
		"place_region": place_region_map(db),
		"region_market": region_market,
		"region_msect": region_msect,
		"heads_by_region": heads_by_region,
		"sect_realm_counts": sect_realm_counts,
		"fused_only": true,
	}


## Shared single-pass seasonal index over places and living people for BOTH WorldEconomy.season and WorldMoney.season.
## Eliminates scanning 5,000+ living people and 1,500+ places twice in S7.
static func build_season_index(db: WorldDB, markets: Array = [], n_realms: int = 0) -> Dictionary:
	if markets.is_empty():
		markets = _sorted_markets(db)
	var region_market := {}
	var region_msect := {}
	for m in markets:
		var mid: String = str(m.id)
		var msid: String = str(m.sect_id)
		for rid in m.regions:
			region_market[rid] = mid
			region_msect[rid] = msid
	var place_region: Dictionary = place_region_map(db)
	var heads_by_region := {}
	var by_market := {}
	var by_sect := {}
	var max_rl: int = maxi(0, n_realms - 1)
	var fixed_realms: bool = n_realms > 0
	var init_sz: int = maxi(1, n_realms) if fixed_realms else 5
	for p in db.living_raw():
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)):
			continue
		var rid: String = str(place_region.get(str(p.get("location_id", "")), ""))
		var rl_raw: int = maxi(0, int(p.get("realm_index", 0)))
		var rl: int = mini(rl_raw, max_rl) if fixed_realms else rl_raw
		if rid != "":
			var hr: Variant = heads_by_region.get(rid)
			if hr == null:
				hr = _zero_heads(maxi(init_sz, rl + 1))
				heads_by_region[rid] = hr
			var hr_arr: Array = hr as Array
			if rl >= hr_arr.size():
				var old_sz: int = hr_arr.size()
				hr_arr.resize(rl + 1)
				for zi in range(old_sz, hr_arr.size()):
					hr_arr[zi] = 0
			hr_arr[rl] = int(hr_arr[rl]) + 1
		if bool(p.get("is_player", false)):
			continue
		var mid: String = str(region_market.get(rid, ""))
		if mid != "":
			var mlist: Variant = by_market.get(mid)
			if mlist == null:
				by_market[mid] = [p]
			else:
				(mlist as Array).append(p)
		var sid: String = str(p.get("sect_id", ""))
		if sid != "":
			var slist: Variant = by_sect.get(sid)
			if slist == null:
				by_sect[sid] = [p]
			else:
				(slist as Array).append(p)
	return {
		"markets": markets,
		"place_region": place_region,
		"region_market": region_market,
		"region_msect": region_msect,
		"heads_by_region": heads_by_region,
		"by_market": by_market,
		"by_sect": by_sect,
	}


# The season's inputs of one market: per class the reached value (Σ value · acc), the population need and, per
# region, value, access and own demand need.
static func _inputs(gd: GameData, db: WorldDB, m: Dictionary, heads_all: Dictionary = {}, wset_all: Dictionary = {}, provs_all: Variant = null, out_reg_val_by_class: Variant = null, prov_econ_cache: Variant = null, in_cfg_opt: Variant = null) -> Dictionary:
	var cfg: Dictionary
	var kinds: Array
	var by_province: bool
	var acc_cfg: Dictionary
	var basket: Array
	var set_w: float
	var n_b: int
	var gm_bundle: Dictionary
	if in_cfg_opt is Dictionary:
		var ic: Dictionary = in_cfg_opt as Dictionary
		cfg = ic.cfg
		kinds = ic.kinds
		by_province = bool(ic.by_province)
		acc_cfg = ic.acc_cfg
		basket = ic.basket
		set_w = float(ic.set_w)
		n_b = int(ic.n_b)
		gm_bundle = ic.gm_bundle
	else:
		cfg = gd.file(FILE)
		kinds = cfg.classes.order
		by_province = db.count(Provinces.TABLE) > 0 and bool(gd.file(Provinces.FILE).get("economy_reads_provinces", false))
		acc_cfg = cfg.access
		basket = cfg.demand.basket
		set_w = float(cfg.demand.set_w)
		n_b = basket.size()
		var sub_floor: Dictionary = cfg.classes.sub_floor
		if _in_k_floors.size() < kinds.size():
			_in_k_floors.resize(kinds.size())
		for ki in kinds.size():
			_in_k_floors[ki] = float(sub_floor.get(kinds[ki], 0.0))
		gm_bundle = Provinces._good_meta_map(gd)
	var cids: Array = m.classes.keys()
	var sect: Dictionary = db.get_record("sects", str(m.sect_id))
	var lv: Dictionary = sect.get("levels", {})
	var heads_by_region: Dictionary = heads_all if not heads_all.is_empty() else _heads(db, gd)
	var wset_by_region: Dictionary = wset_all if not wset_all.is_empty() else _settlement_weight(gd, db)
	var reached := {}
	var reached_g := {}
	var need := {}
	var regions := {}
	for cid in cids:
		reached[cid] = 0.0
		reached_g[cid] = {}
	for k in kinds:
		need[k] = 0.0
	var provs_of: Dictionary = provs_all as Dictionary if provs_all is Dictionary else (_provinces_by_region(db) if by_province else {})
	var tr_lv: float = float(lv.get("trade", 0))
	var mil_lv: float = float(lv.get("military", 0))
	var has_gp_we: bool = db.count(GreatProjects.TABLE) > 0
	if has_gp_we:
		tr_lv += GreatProjects.market_trade_equiv(gd, db, m)
	var tm: float = 1.0 + float(acc_cfg.trade_mult_per_level) * tr_lv
	var inv_dr_tm: float = -1.0 / (float(acc_cfg.d_reach) * tm)
	var lam_road_base: float = float(acc_cfg.lambda_road)
	var road_d_base: float = float(acc_cfg.road_danger)
	var lam_road_dmg: float = lam_road_base * pow(road_d_base, mil_lv)
	var lam_war: float = float(acc_cfg.lambda_war)
	var m_fill: Array = m.fill
	var n_f: int = m_fill.size()
	var n_kinds: int = kinds.size()
	var need_fk: int = n_kinds * n_b
	var m_cls_mask: PackedByteArray = _in_cls_mask; _in_cls_mask = PackedByteArray()
	var reached_c: PackedFloat64Array = _in_reached_c; _in_reached_c = PackedFloat64Array()
	var val_c: PackedFloat64Array = _in_val_c; _in_val_c = PackedFloat64Array()
	var rg_flat: PackedFloat64Array = _in_rg_flat; _in_rg_flat = PackedFloat64Array()
	var fill_k: PackedFloat64Array = _in_fill_k; _in_fill_k = PackedFloat64Array()
	if fill_k.size() < need_fk:
		fill_k.resize(need_fk)
	var k_floors_ro: PackedFloat64Array = _in_k_floors
	for ki in n_kinds:
		var fl_k: float = k_floors_ro[ki]
		var base_ki: int = ki * n_b
		for rl in n_b:
			var f_v: float = float(m_fill[rl]) if rl < n_f else 1.0
			fill_k[base_ki + rl] = float(basket[rl]) * maxf(f_v, fl_k)
	var good_gi: Dictionary = gm_bundle.good_gi
	var gi_to_good: PackedStringArray = gm_bundle.gi_to_good
	var gi_to_ci: PackedInt32Array = gm_bundle.gi_to_ci
	var cls_names: PackedStringArray = gm_bundle.cls_names
	var cls_to_idx: Dictionary = gm_bundle.cls_to_idx
	var n_cls: int = cls_names.size()
	var n_goods: int = gi_to_good.size()
	if m_cls_mask.size() < n_cls:
		m_cls_mask.resize(n_cls)
		reached_c.resize(n_cls)
		val_c.resize(n_cls)
	m_cls_mask.fill(0)
	reached_c.fill(0.0)
	val_c.fill(0.0)
	for cid in cids:
		var ci_m: Variant = cls_to_idx.get(cid)
		if ci_m != null:
			m_cls_mask[int(ci_m)] = 1
	if rg_flat.size() < n_goods:
		rg_flat.resize(n_goods)
	rg_flat.fill(0.0)
	var use_pec: bool = by_province and prov_econ_cache is Dictionary and not (prov_econ_cache as Dictionary).is_empty() and int((prov_econ_cache as Dictionary).get("n_goods", -1)) == n_goods and int((prov_econ_cache as Dictionary).get("n_cls", -1)) == n_cls
	var pec_d: Dictionary = prov_econ_cache as Dictionary if use_pec else {}
	var pec_rid_to_ridx: Dictionary = pec_d.rid_to_ridx if use_pec else {}
	var pec_acc_goods: PackedFloat64Array = pec_d.reg_acc_goods if use_pec else PackedFloat64Array()
	var pec_nz_goods: Array = pec_d.get("reg_nz_goods", []) if use_pec else []
	var pec_lost_c: PackedFloat64Array = pec_d.reg_lost_c if use_pec else PackedFloat64Array()
	var pec_wsum: PackedFloat64Array = pec_d.reg_wsum if use_pec else PackedFloat64Array()
	var pec_asum: PackedFloat64Array = pec_d.reg_asum if use_pec else PackedFloat64Array()
	var store_rvc: bool = out_reg_val_by_class is Dictionary
	var rvc_out: Dictionary = out_reg_val_by_class as Dictionary if store_rvc else {}
	var reg_recs := {}
	for rid in m.regions:
		var r: Dictionary = db.get_record("regions", rid)
		reg_recs[rid] = r
		var reach: float = exp(float(m.regions[rid].d) * inv_dr_tm)
		var lrd_r: float = lam_road_dmg
		if has_gp_we:
			var gp_mil_r: float = GreatProjects.region_military_safe_equiv(gd, db, str(rid))
			if gp_mil_r > 0.0:
				lrd_r = lam_road_base * pow(road_d_base, mil_lv + gp_mil_r)
		var safe: float = clampf(1.0 - lrd_r * (1.0 - reach) - (lam_war if bool(r.get("war", false)) else 0.0), 0.0, 1.0)
		var acc: float = reach * safe
		if use_pec:
			var ridx_v: Variant = pec_rid_to_ridx.get(rid)
			if ridx_v != null:
				var ridx: int = int(ridx_v)
				var wsum: float = pec_wsum[ridx]
				acc = (pec_asum[ridx] * safe) / wsum if wsum > 0.0 else safe
				var rg_base: int = ridx * n_goods
				if ridx < pec_nz_goods.size():
					for gi_v in pec_nz_goods[ridx] as Array:
						var gi: int = int(gi_v)
						var gva: float = pec_acc_goods[rg_base + gi]
						if gva != 0.0:
							var ci_g: int = gi_to_ci[gi]
							if m_cls_mask[ci_g] == 1:
								var ga_s: float = gva * safe
								rg_flat[gi] += ga_s
								reached_c[ci_g] += ga_s
								val_c[ci_g] += gva
				else:
					for gi in n_goods:
						var gva: float = pec_acc_goods[rg_base + gi]
						if gva != 0.0:
							var ci_g: int = gi_to_ci[gi]
							if m_cls_mask[ci_g] == 1:
								var ga_s: float = gva * safe
								rg_flat[gi] += ga_s
								reached_c[ci_g] += ga_s
								val_c[ci_g] += gva
				var rc_base: int = ridx * n_cls
				for ci in n_cls:
					if m_cls_mask[ci] == 1:
						val_c[ci] += pec_lost_c[rc_base + ci]
			else:
				acc = safe
		elif by_province:
			var wsum: float = 0.0
			var asum: float = 0.0
			for v in provs_of.get(rid, []):
				var a_v: float = float(v.get("access", 1.0)) * safe
				var pv: Dictionary = v.get("production_value", {})
				for g in pv:
					var gv: float = float(pv[g])
					var ga: float = gv * a_v
					wsum += gv
					asum += ga
					var gi_v: Variant = good_gi.get(g)
					var gi: int
					if gi_v != null:
						gi = int(gi_v)
					else:
						gi = Provinces._register_good(gd, gm_bundle, str(g))
						gi_to_good = gm_bundle.gi_to_good
						gi_to_ci = gm_bundle.gi_to_ci
						cls_names = gm_bundle.cls_names
						if gi_to_good.size() > n_goods:
							var old_ng: int = n_goods
							n_goods = gi_to_good.size()
							if rg_flat.size() < n_goods:
								rg_flat.resize(n_goods)
							for gi_z in range(old_ng, n_goods):
								rg_flat[gi_z] = 0.0
						if cls_names.size() > n_cls:
							var old_nc: int = n_cls
							n_cls = cls_names.size()
							if m_cls_mask.size() < n_cls:
								m_cls_mask.resize(n_cls)
								reached_c.resize(n_cls)
								val_c.resize(n_cls)
							for ci_n in range(old_nc, n_cls):
								m_cls_mask[ci_n] = 1 if m.classes.has(cls_names[ci_n]) else 0
								reached_c[ci_n] = 0.0
								val_c[ci_n] = 0.0
					var ci: int = gi_to_ci[gi]
					if m_cls_mask[ci] == 1:
						rg_flat[gi] += ga
						val_c[ci] += gv
						reached_c[ci] += ga
			acc = asum / wsum if wsum > 0.0 else safe
		else:
			var rpv: Dictionary = r.get("production_value", {})
			for g in rpv:
				var gv: float = float(rpv[g])
				var ga: float = gv * acc
				var gi_v: Variant = good_gi.get(g)
				var gi: int
				if gi_v != null:
					gi = int(gi_v)
				else:
					gi = Provinces._register_good(gd, gm_bundle, str(g))
					gi_to_good = gm_bundle.gi_to_good
					gi_to_ci = gm_bundle.gi_to_ci
					cls_names = gm_bundle.cls_names
					if gi_to_good.size() > n_goods:
						var old_ng2: int = n_goods
						n_goods = gi_to_good.size()
						if rg_flat.size() < n_goods:
							rg_flat.resize(n_goods)
						for gi_z2 in range(old_ng2, n_goods):
							rg_flat[gi_z2] = 0.0
					if cls_names.size() > n_cls:
						var old_nc2: int = n_cls
						n_cls = cls_names.size()
						if m_cls_mask.size() < n_cls:
							m_cls_mask.resize(n_cls)
							reached_c.resize(n_cls)
							val_c.resize(n_cls)
						for ci_n2 in range(old_nc2, n_cls):
							m_cls_mask[ci_n2] = 1 if m.classes.has(cls_names[ci_n2]) else 0
							reached_c[ci_n2] = 0.0
							val_c[ci_n2] = 0.0
				var ci: int = gi_to_ci[gi]
				if m_cls_mask[ci] == 1:
					rg_flat[gi] += ga
					val_c[ci] += gv
					reached_c[ci] += ga
		var val := {}
		for ci in n_cls:
			if m_cls_mask[ci] == 1:
				val[cls_names[ci]] = val_c[ci]
				val_c[ci] = 0.0
		if store_rvc:
			rvc_out[rid] = val
		var heads: Array = heads_by_region.get(rid, [])
		var sw_r: float = set_w * float(wset_by_region.get(rid, 0.0))
		var n_hb: int = mini(heads.size(), n_b)
		var nd := {}
		for ki in n_kinds:
			var k: Variant = kinds[ki]
			var t: float = sw_r
			var base_ki: int = ki * n_b
			for rl in n_hb:
				var h_rl: int = int(heads[rl])
				if h_rl > 0:
					t += float(h_rl) * fill_k[base_ki + rl]
			nd[k] = t
			need[k] = float(need[k]) + t
		regions[rid] = {"acc": acc, "value": val, "need": nd}
		r["d_loc"] = nd   # Provinces F6: the region's own demand by kind, shared out to its provinces next season
	for ci in n_cls:
		if m_cls_mask[ci] == 1:
			reached[cls_names[ci]] = reached_c[ci]
	for gi in n_goods:
		var rgv: float = rg_flat[gi]
		if rgv != 0.0:
			var rgc: Dictionary = reached_g[cls_names[gi_to_ci[gi]]]
			rgc[gi_to_good[gi]] = rgv
	_in_cls_mask = m_cls_mask
	_in_reached_c = reached_c
	_in_val_c = val_c
	_in_rg_flat = rg_flat
	_in_fill_k = fill_k
	return {"collect": _collect(cfg, int(lv.get("holdings", 0))), "reached": reached, "reached_g": reached_g, "need": need, "regions": regions, "reg_recs": reg_recs}


# The settlement provinces of each region: {region id: [province records]} (cached per world — static topology).
static func _provinces_by_region(db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var n_pv: int = db.count(Provinces.TABLE)
	var hit: Variant = _provs_by_reg_cache.get(db_id)
	if hit is Array and int((hit as Array)[0]) == n_pv:
		return (hit as Array)[1] as Dictionary
	var out := {}
	for v in db.all(Provinces.TABLE):
		if str(v.kind) != "settlement":
			continue
		var rid: String = str(v.get("region_id", ""))
		if not out.has(rid):
			out[rid] = []
		out[rid].append(v)
	_provs_by_reg_cache[db_id] = [n_pv, out]
	return out


# Sects F2: collect = s_max · (H + 1) / (H + 1 + H_half).
static func _collect(cfg: Dictionary, holdings: int) -> float:
	var s_max: float = float(cfg.supply.s_max)
	var half: float = float(cfg.supply.get("h_half", 6))
	return s_max * (holdings + 1) / (holdings + 1 + half)


# Heads by realm per region (the contract's pop_cultivators).
static func _heads(db: WorldDB, gd: GameData = null) -> Dictionary:
	var place_region := {}
	for pl in db.all("places"):
		place_region[str(pl.id)] = str(pl.get("region_id", ""))
	var has_gd_realms: bool = gd != null and not gd.realms().is_empty()
	var r_cnt: int = gd.realms().size() if has_gd_realms else 5
	var max_rl: int = maxi(0, r_cnt - 1)
	var out := {}
	for p in db.living():
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)):
			continue
		var rid: String = str(place_region.get(str(p.get("location_id", "")), ""))
		if rid == "":
			continue
		var rl_raw: int = maxi(0, int(p.get("realm_index", 0)))
		var rl: int = mini(rl_raw, max_rl) if has_gd_realms else rl_raw
		if not out.has(rid):
			out[rid] = _zero_heads(maxi(r_cnt, rl + 1))
		var arr: Array = out[rid] as Array
		if rl >= arr.size():
			var old_sz: int = arr.size()
			arr.resize(rl + 1)
			for zi in range(old_sz, arr.size()):
				arr[zi] = 0
		arr[rl] = int(arr[rl]) + 1
	return out


# The contract's pop_settlement_weight per region: Σ of Travel & Map Formula H2's population P of its settlements
# (the kind weights city 8, town 4, market 3, village 1 where a place has no population record).
static func _settlement_weight(gd: GameData, db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var n_pl: int = db.count("places")
	var hit: Variant = _wset_cache.get(db_id)
	if hit is Array and int((hit as Array)[0]) == n_pl:
		return (hit as Array)[1] as Dictionary
	var pl_hit: Variant = _wset_places_cache.get(db_id)
	var rows: Array
	if pl_hit is Array and int((pl_hit as Array)[0]) == n_pl:
		rows = (pl_hit as Array)[1] as Array
	else:
		var w: Dictionary = gd.file(FILE).shop.w_place
		rows = []
		for p in db.all("places"):
			var pk: String = str(p.get("kind", ""))
			if not w.has(pk) or bool(p.get("hidden", false)):
				continue
			rows.append([p, str(p.get("region_id", "")), float(w[pk])])
		_wset_places_cache[db_id] = [n_pl, rows]
	var out := {}
	for row in rows:
		var p: Dictionary = row[0]
		var loc_v: Variant = p.get("local")
		var pop: float = float((loc_v as Dictionary).pop) if loc_v is Dictionary else float(row[2])
		var rid: String = row[1]
		out[rid] = float(out.get(rid, 0.0)) + pop
	_wset_cache[db_id] = [n_pl, out]
	return out


# Formula C's calibration and Formula D's starting stock: Σ_m S / Σ_m D = 1 + dk · (c_ref − 1) for each class, D at
# the season-0 baskets with no shocks or spending; then each market starts at cover c_ref (stock max(0, c_ref · D − S)).
static func _calibrate(gd: GameData, db: WorldDB) -> void:
	var cfg: Dictionary = gd.file(FILE)
	var kinds: Array = cfg.classes.order
	var markets: Array = _sorted_markets(db)
	var ins := {}
	var s_tot := {}
	var n_tot := {}
	for k in kinds:
		s_tot[k] = 0.0
		n_tot[k] = 0.0
	var heads_all := _heads(db, gd)
	var wset_all := _settlement_weight(gd, db)
	for m in markets:
		ins[str(m.id)] = _inputs(gd, db, m, heads_all, wset_all)
	# Trade Goods Formulas E and G: the crafted classes at rest, and the raw inputs their workshops draw; with the sects'
	# goods spending (Formula C's goods_frac term), d_scale is solved against them (AC-RE-51)
	var reached := {}
	for mid in ins:
		var rg := {}
		for cid in ins[mid].reached_g:
			for g in ins[mid].reached_g[cid]:
				rg[g] = float(ins[mid].reached_g[cid][g])
		reached[mid] = rg
	var craft_draw: Dictionary = CraftEconomy.build(gd, db, CraftEconomy.heads_by_market(db, heads_all, [], gd.realms().size()), reached)
	var sect_k := {}
	for m in markets:
		var sd := _sect_raw_demand(gd, db, m)
		for k in sd:
			sect_k[k] = float(sect_k.get(k, 0.0)) + float(sd[k])
	var craft_kind := {}
	var craft_cls := {}
	for mid in craft_draw:
		for g in craft_draw[mid]:
			var gk: String = kind_of(gd, str(g))
			craft_kind[gk] = float(craft_kind.get(gk, 0.0)) + float(craft_draw[mid][g])
			var gc: String = class_of(gd, str(g))
			if not craft_cls.has(mid):
				craft_cls[mid] = {}
			craft_cls[mid][gc] = float(craft_cls[mid].get(gc, 0.0)) + float(craft_draw[mid][g])
	var s_cls := {}
	for m in markets:
		var x: Dictionary = ins[str(m.id)]
		for cid in m.classes:
			var k: String = kind_of_class(cid)
			var sv: float = EconomyRules.supply(cfg, float(x.collect), float(x.reached[cid]))
			s_tot[k] = float(s_tot[k]) + sv
			s_cls[cid] = float(s_cls.get(cid, 0.0)) + sv
		for k in kinds:
			n_tot[k] = float(n_tot[k]) + float(cfg.classes.bmix.get(k, 0.0)) * float(x.need[k])
	var dscale := {}
	for k in kinds:
		var target: float = 1.0 + float(cfg.classes.dk[k]) * (float(cfg.classes.c_ref[k]) - 1.0)
		dscale[k] = 1.0 if float(n_tot[k]) <= 0.0 else maxf(0.0, float(s_tot[k]) / target - float(craft_kind.get(k, 0.0)) - float(sect_k.get(k, 0.0))) / float(n_tot[k])
	var bs := {}
	for cid in s_cls:   # Trade Goods rule 8a: a band's share of its kind's season-0 world supply
		var k: String = kind_of_class(cid)
		bs[cid] = 0.0 if float(s_tot[k]) <= 0.0 else float(s_cls[cid]) / float(s_tot[k])
	for m in markets:
		var x: Dictionary = ins[str(m.id)]
		var sd_m := _sect_raw_demand(gd, db, m)
		for cid in m.classes:
			var k: String = kind_of_class(cid)
			var c: Dictionary = m.classes[cid]
			c.d_scale = dscale[k]
			c.bs = float(bs.get(cid, 0.0))
			var s: float = EconomyRules.supply(cfg, float(x.collect), float(x.reached[cid]))
			var d: float = c.bs * (EconomyRules.demand(cfg, k, float(dscale[k]), float(x.need[k])) + float(sd_m.get(k, 0.0))) + float(craft_cls.get(str(m.id), {}).get(cid, 0.0))
			c.d_min = maxf(1.0, float(cfg.demand.d_min_share) * d)
			c.stock = maxf(0.0, float(cfg.classes.c_ref[k]) * d - s)
			if c.stock <= 0.0:   # a glut market starts with what its first season would leave (Formula D), so its shelves are not empty
				c.stock = (1.0 - float(cfg.classes.dk[k])) * maxf(0.0, s - d)
			# the starting pool is made of the market's own goods in their supply shares (all on the shelf)
			var pool := {}
			var rg: Dictionary = x.reached_g[cid]
			var rsum: float = 0.0
			for g in rg:
				rsum += float(rg[g])
			for g in rg:
				if rsum > 0.0 and float(rg[g]) > 0.0:
					pool[g] = c.stock * float(rg[g]) / rsum
			c.pool = pool
			c.stock_sh = _shelved(gd, pool)
			c.s = s
			c.d = d
			c.cover = (c.stock + s) / maxf(d, c.d_min)
		for rid in x.regions:   # each region's own demand (Formula L1's D_r), which the shops' slippage reads from day one
			var d_own := {}
			for cid in m.classes:
				var k: String = kind_of_class(cid)
				d_own[cid] = float(bs.get(cid, 0.0)) * float(dscale[k]) * float(cfg.classes.bmix.get(k, 0.0)) * float(x.regions[rid].need[k])
			m.regions[rid]["d_r"] = d_own
	db.put(TABLE, {"id": "mk_calibration", "d_scale": dscale, "bs": bs})


# The shelved part of a class pool: goods at one unit or more (Trade Goods Formula B).
static func _shelved(gd: GameData, pool: Dictionary) -> float:
	var t: float = 0.0
	for g in pool:
		if float(pool[g]) >= TradeGoods.unit_value(gd, str(g)):
			t += float(pool[g])
	return t


## One season of every market (rule 19 steps (a), (c), (d), (e)): supply and demand, the flows on the links between
## markets (Formula F, paid pool to pool with the importer's tariff to its sect, Formula H), then stock, price, local
## prices and the price_index written back to the regions. [param money] books the flows' payments (a ledger over
## [param db] when null).
static func season(gd: GameData, db: WorldDB, money: MoneyLedger = null, shared_idx: Variant = null) -> void:
	var cfg: Dictionary = gd.file(FILE)
	if money == null:
		money = MoneyLedger.new(db)
	var idx_d: Dictionary = shared_idx as Dictionary if shared_idx is Dictionary else {}
	if not bool(idx_d.get("regions_synced", false)):
		_sync_regions(db, gd)
	var markets: Array = idx_d.get("markets", [])
	if markets.is_empty():
		markets = _sorted_markets(db)
	for m in markets:
		if str(m.get("primary_market_place_id", "")) == "":
			Market.resolve_primary_market_place(gd, db, m, true)
	var ins := {}
	var pre := {}
	var heads_all: Dictionary = idx_d.get("heads_by_region", {}) if not idx_d.is_empty() else _heads(db, gd)
	var wset_all := _settlement_weight(gd, db)
	var by_province: bool = db.count(Provinces.TABLE) > 0 and bool(gd.file(Provinces.FILE).get("economy_reads_provinces", false))
	var provs_all: Variant = _provinces_by_region(db) if by_province else null
	var uval_map: Dictionary = TradeGoods.unit_value_map(gd)
	var mil_by_great: Dictionary = {}
	var sect_raw_all: Dictionary = _all_sect_raw_demand(gd, db, mil_by_great)
	var player_cap_f: float = float(cfg.shop.player_cap)
	var c_short_f: float = float(cfg.price.c_short)
	var p_alpha: float = float(cfg.price.alpha)
	var cls_cfg: Dictionary = cfg.classes
	var dk_map: Dictionary = cls_cfg.dk
	var scap_map: Dictionary = cls_cfg.s_cap
	var bmix_map: Dictionary = cls_cfg.bmix
	var p_max_map: Dictionary = cls_cfg.p_max
	var p_maxeff_map: Dictionary = cls_cfg.p_maxeff
	var p_min_map: Dictionary = cls_cfg.p_min
	var c_ref_map: Dictionary = cls_cfg.c_ref
	var eps_map: Dictionary = cls_cfg.eps
	var delta_map: Dictionary = cls_cfg.delta
	var h0_f: float = float(cfg.supply.h0)
	var inv_smax_1mh0: float = (1.0 - h0_f) / float(cfg.supply.s_max)
	var prov_econ_cache: Variant = idx_d.get("prov_econ_cache", null)
	var reg_val_by_class: Variant = {} if shared_idx is Dictionary else null
	var empty_ro := {}
	# Hoist per-kind config lookups once per season for all 11 _inputs() calls.
	var kinds_hoist: Array = cls_cfg.order
	var sub_floor_hoist: Dictionary = cls_cfg.sub_floor
	if _in_k_floors.size() < kinds_hoist.size():
		_in_k_floors.resize(kinds_hoist.size())
	for ki_h in kinds_hoist.size():
		_in_k_floors[ki_h] = float(sub_floor_hoist.get(kinds_hoist[ki_h], 0.0))
	var basket_hoist: Array = cfg.demand.basket
	var in_cfg_hoist := {
		"cfg": cfg,
		"kinds": kinds_hoist,
		"by_province": by_province,
		"acc_cfg": cfg.access,
		"basket": basket_hoist,
		"set_w": float(cfg.demand.set_w),
		"n_b": basket_hoist.size(),
		"gm_bundle": Provinces._good_meta_map(gd),
	}
	for m in markets:   # (c) supply before flows, and demand
		var mid: String = str(m.id)
		var x := _inputs(gd, db, m, heads_all, wset_all, provs_all, reg_val_by_class, prov_econ_cache, in_cfg_hoist)
		ins[mid] = x
		var sd_m: Dictionary = sect_raw_all.get(str(m.sect_id), empty_ro)
		var pl: Dictionary = m.get("player", empty_ro)
		var has_pl: bool = not pl.is_empty()
		var pl_buy: Dictionary = pl.get("buy", empty_ro) if has_pl else empty_ro
		var pl_sell: Dictionary = pl.get("sell", empty_ro) if has_pl else empty_ro
		var pl_sold_g: Dictionary = pl.get("sold_g", empty_ro) if has_pl else empty_ro
		var pl_bought_g: Dictionary = pl.get("bought_g", empty_ro) if has_pl else empty_ro
		var hf: float = h0_f + inv_smax_1mh0 * float(x.collect)
		var row := {}
		var x_reached: Dictionary = x.reached
		var x_need: Dictionary = x.need
		var x_reached_g: Dictionary = x.reached_g
		for cid in m.classes:
			var c: Dictionary = m.classes[cid]
			var k: String = str(c.get("kind", kind_of_class(cid)))
			c["tariff_in"] = 0.0
			var s: float = hf * float(x_reached[cid])
			var d_pre: float = float(c.bs) * (maxf(0.0, float(c.d_scale) * float(bmix_map.get(k, 0.0)) * float(x_need[k])) + float(sd_m.get(k, 0.0)))
			var p_eff: float = 0.0
			if has_pl:
				var cap: float = player_cap_f * d_pre
				p_eff = clampf(float(pl_buy.get(cid, 0.0)) - float(pl_sell.get(cid, 0.0)), -cap, cap)
			var own: Dictionary = x_reached_g[cid]
			for g in own:
				own[g] = hf * float(own[g])
			var sold: Dictionary = pl_sold_g.get(cid, empty_ro) if has_pl else empty_ro
			var bought: Dictionary = (pl_bought_g.get(cid, {}) as Dictionary).duplicate() if has_pl else {}
			var c_pool: Dictionary = c.pool
			var x_pre := {}
			var sh_tot: float = 0.0
			var s_sh: float = 0.0
			var has_sold: bool = has_pl and not sold.is_empty()
			var has_bought: bool = has_pl and not bought.is_empty()
			var sh_n: int = 0
			var x_tot: float = 0.0
			if not has_sold and not has_bought:
				var need_cap: int = c_pool.size()
				if _sh_keys.size() < need_cap:
					_sh_keys.resize(need_cap)
					_sh_xp.resize(need_cap)
				for g in c_pool:
					var pv: float = float(c_pool[g])
					var ov: float = float(own.get(g, 0.0))
					var xp: float = maxf(0.0, pv + ov)
					x_pre[g] = xp
					x_tot += xp
					if pv >= float(uval_map.get(g, 1.0)):
						sh_tot += xp
						s_sh += ov
						_sh_keys[sh_n] = str(g)
						_sh_xp[sh_n] = xp
						sh_n += 1
				for g in own:
					if not c_pool.has(g):
						var xp2: float = maxf(0.0, float(own[g]))
						x_pre[g] = xp2
						x_tot += xp2
			else:
				var seen_g := {}
				for g in c_pool: seen_g[g] = true
				for g in own: seen_g[g] = true
				if has_sold:
					for g in sold: seen_g[g] = true
				if has_bought:
					for g in bought: seen_g[g] = true
				if _sh_keys.size() < seen_g.size():
					_sh_keys.resize(seen_g.size())
					_sh_xp.resize(seen_g.size())
				for g in seen_g:
					var pv: float = float(c_pool.get(g, 0.0))
					var ov: float = float(own.get(g, 0.0))
					var sv: float = float(sold.get(g, 0.0)) if has_sold else 0.0
					var vg: float = pv + ov + sv
					var xp: float = maxf(0.0, vg - minf(float(bought.get(g, 0.0)), vg)) if has_bought else maxf(0.0, vg)
					x_pre[g] = xp
					x_tot += xp
					if pv >= float(uval_map.get(g, 1.0)):
						sh_tot += xp
						s_sh += ov
						_sh_keys[sh_n] = str(g)
						_sh_xp[sh_n] = xp
						sh_n += 1
			var ex := {}
			if sh_tot > 0.0:
				var inv_sh: float = 1.0 / sh_tot
				for ski in sh_n:
					ex[_sh_keys[ski]] = _sh_xp[ski] * inv_sh
			var d_final: float = maxf(0.0, d_pre + p_eff)
			row[cid] = {"s": s, "s_sh": s_sh, "d": d_final, "imp": 0.0, "exp": 0.0, "own": own, "sold": sold,
				"bought": bought, "x_pre": x_pre, "x_tot": x_tot, "ex": ex, "avail": maxf(0.0, sh_tot - d_final), "imp_g": {}}
		pre[mid] = row
	if store_rvc_outer(shared_idx, reg_val_by_class):
		pass
	CraftEconomy.draw_inputs(gd, db, pre, markets, ins)   # Trade Goods Formulas F and G: the workshops' draw and craft_in demand
	for mid in pre:
		var p_m: Dictionary = pre[mid]
		for cid in p_m:
			var r_c: Dictionary = p_m[cid]
			r_c["avail"] = maxf(0.0, float(r_c.avail) - float(r_c.get("craft_in", 0.0)))
	if bool(cfg.links.get("enabled", true)):
		_flows(gd, db, money, pre)   # (d)
	else:
		for l_off in db.get_record(TABLE, "mk_links").get("links", []):
			if l_off is Dictionary:
				(l_off as Dictionary)["flow_ab"] = 0.0
				(l_off as Dictionary)["flow_ba"] = 0.0
	if _season_native_tail(gd, db, cfg, markets, ins, pre, heads_all, mil_by_great):
		return
	var db_id_ck: int = db.get_instance_id()
	var ck_db_v: Variant = _compose_keys_cache.get(db_id_ck)
	var ck_db: Dictionary
	if ck_db_v is Dictionary:
		ck_db = ck_db_v as Dictionary
	else:
		if _compose_keys_cache.size() >= 8:
			_compose_keys_cache.clear()
		ck_db = {}
		_compose_keys_cache[db_id_ck] = ck_db
	for m in markets:   # (e)
		var mid: String = str(m.id)
		var x: Dictionary = ins[mid]
		var x_regs: Dictionary = x.regions
		var p_m: Dictionary = pre[mid]
		var ck_m_v: Variant = ck_db.get(mid)
		var ck_m: Dictionary
		if ck_m_v is Dictionary:
			ck_m = ck_m_v as Dictionary
		else:
			ck_m = {}
			ck_db[mid] = ck_m
		var tot_value := {}
		var tot_d := {}
		for cid in m.classes:
			var c: Dictionary = m.classes[cid]
			var k: String = str(c.get("kind", kind_of_class(cid)))
			var r: Dictionary = p_m[cid]
			var r_imp: float = float(r.imp)
			var r_exp: float = float(r.exp)
			var s: float = float(r.s) + r_imp - r_exp
			var d: float = float(r.d)
			var c_dmin: float = float(c.d_min)
			var c_p_old: float = float(c.p)
			var strained: bool = float(c.cover) < c_short_f
			var p_hi: float = float(p_maxeff_map[k] if strained else p_max_map[k])
			var cover_new: float = (float(c.stock_sh) + float(r.s_sh) + r_imp - r_exp) / maxf(d, c_dmin)
			var p_star: float = p_hi if cover_new <= 0.0 else clampf(pow(cover_new / float(c_ref_map[k]), -float(eps_map[k])), float(p_min_map[k]), p_hi)
			var dl_k: float = float(delta_map[k])
			var p_new: float = snappedf(clampf(c_p_old * pow(p_star / c_p_old, p_alpha), c_p_old / dl_k, c_p_old * dl_k), 0.000001)
			var total: float = r_imp + float(r.x_tot)
			var left: float = maxf(0.0, total - r_exp - d)
			var d_shared: float = maxf(0.0, d - float(r.get("craft_in", 0.0)))
			var spoil: float = float(dk_map[k]) * left
			var over: float = maxf(0.0, (left - spoil) - float(scap_map[k]) * maxf(d, c_dmin))
			var ck_c_v: Variant = ck_m.get(cid)
			var ck_c: Array
			if ck_c_v is Array:
				ck_c = ck_c_v as Array
			else:
				ck_c = []
				ck_m[cid] = ck_c
			var comp := TradeGoods.compose(cfg, c.pool, r.own, r.imp_g, r.sold, r.bought, r_exp + d_shared + spoil + over, r_exp, uval_map, false, ck_c)
			var new_pool: Dictionary = comp.pool
			c.pool = new_pool
			c.stock_sh = float(comp.shelved)
			c.short = maxf(0.0, d - (total - r_exp))
			c.p = p_new
			c.cover = cover_new
			c.s = s
			c.d = d
			c.imp = r_imp
			c.exp = r_exp
			c.stock = float(comp.total)
			var tv: float = 0.0
			var td: float = 0.0
			var bs_ds_bmix: float = float(c.bs) * float(c.d_scale) * float(bmix_map.get(k, 0.0))
			for rid in x_regs:
				var xr: Dictionary = x_regs[rid]
				tv += float(xr.value[cid])
				td += bs_ds_bmix * float(xr.need[k])
			tot_value[cid] = tv
			tot_d[cid] = td
		_local_prices(gd, db, m, x, tot_value, tot_d)
	CraftEconomy.settle(gd, db, CraftEconomy.heads_by_market(db, heads_all, markets, gd.realms().size()), markets, mil_by_great)   # crafted demand, prices, next plans
	for m in markets:   # crafted local prices are the market's (regional crafted supply comes later)
		var crafted_pi := {}
		var kw := {}
		var m_crafted: Dictionary = m.get("crafted", {})
		for cid in m_crafted:
			var cc: Dictionary = m_crafted[cid]
			var cp: float = float(cc.p)
			crafted_pi[cid] = cp
			var kk: String = str(cc.kind)
			var kw_e: Variant = kw.get(kk)
			var cd_w: float = maxf(float(cc.d), 1e-6)
			if kw_e == null:
				kw[kk] = [cd_w * cp, cd_w]
			else:
				(kw_e as Array)[0] = float((kw_e as Array)[0]) + cd_w * cp
				(kw_e as Array)[1] = float((kw_e as Array)[1]) + cd_w
		for kk in kw:   # each crafted kind's demand-weighted price (the basket reads the pill one)
			var kw_a: Array = kw[kk]
			crafted_pi[kk] = snappedf(float(kw_a[0]) / maxf(float(kw_a[1]), 1e-12), 0.000001)
		var x_reg_recs: Dictionary = (ins[str(m.id)] as Dictionary).get("reg_recs", {})
		for rid in m.regions:
			var r_v: Variant = x_reg_recs.get(rid)
			var r: Dictionary = r_v as Dictionary if r_v != null else db.get_record("regions", rid)
			var pi: Dictionary = r.get("price_index", {})
			for ck in crafted_pi:
				pi[ck] = crafted_pi[ck]
			r["price_index"] = pi
		m["player_last"] = m.get("player", {})
		m["player"] = {}
		m.season = int(m.season) + 1
	_world_shares(db, markets)


## Stores the outer `reg_val_by_class` summary map into [param shared_idx] when both arguments are Dictionaries.
static func store_rvc_outer(shared_idx: Variant, rvc: Variant) -> bool:
	if shared_idx is Dictionary and rvc is Dictionary:
		(shared_idx as Dictionary)["reg_val_by_class"] = rvc
		return true
	return false


static func _native_econ_meta(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var hit: Variant = _native_econ_meta_cache.get(gid)
	if hit is Dictionary and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd):
		return hit as Dictionary
	var cfg: Dictionary = gd.file(FILE)
	var cls_cfg: Dictionary = cfg.classes
	var kind_list := PackedStringArray()
	var kind_to_ki: Dictionary = {}
	for k in cls_cfg.order:
		var ks: String = str(k)
		kind_to_ki[ks] = kind_list.size()
		kind_list.append(ks)
	var n_kinds: int = kind_list.size()
	if n_kinds == 0:
		return {}
	var cids: Array = class_ids(gd)
	var n_cls: int = cids.size()
	if n_cls == 0:
		return {}
	var cls_list := PackedStringArray()
	var cls_to_ci: Dictionary = {}
	var cls_kind := PackedInt32Array()
	var kind_has_classes := PackedByteArray()
	kind_has_classes.resize(n_kinds)
	kind_has_classes.fill(0)
	for cid_v in cids:
		var cid: String = str(cid_v)
		var kc: String = kind_of_class(cid)
		if not kind_to_ki.has(kc):
			return {}
		var ki: int = int(kind_to_ki[kc])
		cls_to_ci[cid] = cls_list.size()
		cls_list.append(cid)
		cls_kind.append(ki)
		kind_has_classes[ki] = 1

	var gm: Dictionary = Provinces._good_meta_map(gd)
	var rmeta: Dictionary = CraftEconomy._recipe_meta(gd)
	var uval_map: Dictionary = TradeGoods.unit_value_map(gd)
	var cand_seen: Dictionary = {}
	for gs_v in gm.gi_to_good:
		cand_seen[str(gs_v)] = true
	for gs_v in rmeta.all_goods:
		cand_seen[str(gs_v)] = true
	var cand_sorted: Array = cand_seen.keys()
	cand_sorted.sort()

	var good_list := PackedStringArray()
	var good_to_gi: Dictionary = {}
	var good_cls := PackedInt32Array()
	var good_uval := PackedFloat64Array()
	var cls_goods_lists: Array = []
	for _ci in n_cls:
		cls_goods_lists.append(PackedInt32Array())
	for gs_v in cand_sorted:
		var gs: String = str(gs_v)
		var rc: String = class_of(gd, gs)
		if not cls_to_ci.has(rc):
			continue
		var ci_g: int = int(cls_to_ci[rc])
		var gi: int = good_list.size()
		good_to_gi[gs] = gi
		good_list.append(gs)
		good_cls.append(ci_g)
		good_uval.append(float(uval_map.get(gs, 1.0)))
		var cgl: PackedInt32Array = cls_goods_lists[ci_g]
		cgl.append(gi)
		cls_goods_lists[ci_g] = cgl
	if good_list.is_empty():
		return {}

	var craft_meta: Dictionary = CraftEconomy.native_settle_meta(gd, good_to_gi)
	var built := {
		"kind_list": kind_list,
		"kind_to_ki": kind_to_ki,
		"kind_has_classes": kind_has_classes,
		"cls_list": cls_list,
		"cls_to_ci": cls_to_ci,
		"cls_kind": cls_kind,
		"good_list": good_list,
		"good_to_gi": good_to_gi,
		"good_cls": good_cls,
		"good_uval": good_uval,
		"cls_goods_lists": cls_goods_lists,
		"craft_meta": craft_meta,
	}
	if _native_econ_meta_cache.size() >= 16:
		var dead: Array = []
		for k in _native_econ_meta_cache:
			if not is_instance_id_valid(int(k)):
				dead.append(k)
		for k in dead:
			_native_econ_meta_cache.erase(k)
		if _native_econ_meta_cache.size() >= 16:
			_native_econ_meta_cache.clear()
	_native_econ_meta_cache[gid] = built
	return built


# Native C++17 fast path for WorldEconomy.season() stage (e) + _local_prices + CraftEconomy.settle + crafted price_index + _world_shares.
# Validates full schema invariants before mutating any state; returns false to fall back transparently to GDScript.
static func _season_native_tail(
		gd: GameData,
		db: WorldDB,
		cfg: Dictionary,
		markets: Array,
		ins: Dictionary,
		pre: Dictionary,
		heads_all: Dictionary,
		mil_by_great: Dictionary) -> bool:
	if not _WorldSimBackend.is_native_available() or markets.is_empty():
		return false
	var emeta: Dictionary = _native_econ_meta(gd)
	if emeta.is_empty():
		return false
	var cls_cfg: Dictionary = cfg.classes
	var kind_list: PackedStringArray = emeta.kind_list
	var kind_has_classes: PackedByteArray = emeta.kind_has_classes
	var cls_list: PackedStringArray = emeta.cls_list
	var cls_kind: PackedInt32Array = emeta.cls_kind
	var good_list: PackedStringArray = emeta.good_list
	var good_to_gi: Dictionary = emeta.good_to_gi
	var good_cls: PackedInt32Array = emeta.good_cls
	var good_uval: PackedFloat64Array = emeta.good_uval
	var cls_goods_lists: Array = emeta.cls_goods_lists
	var craft_meta: Dictionary = emeta.craft_meta

	var n_markets: int = markets.size()
	var n_cls: int = cls_list.size()
	var n_kinds: int = kind_list.size()
	var n_goods: int = good_list.size()
	if Array(cls_cfg.order).size() != n_kinds:
		return false
	for ki in n_kinds:
		if str(cls_cfg.order[ki]) != kind_list[ki]:
			return false

	# Validate raw class & optional crafted class schema across every market before mutating anything.
	var m_has_crafted := PackedByteArray()
	m_has_crafted.resize(n_markets)
	var any_has_crafted: bool = false
	var cc_list: Array = craft_meta.get("cc_list", [])
	var n_cc: int = int(craft_meta.get("n_craft_classes", 0))
	var ck_names: PackedStringArray = craft_meta.get("ck_names", PackedStringArray())
	var cc_kind: PackedInt32Array = craft_meta.get("cc_kind", PackedInt32Array())
	var n_regions: int = 0
	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var mid: String = str(m.id)
		var m_cls: Dictionary = m.classes
		if m_cls.size() != n_cls:
			return false
		var pm_v: Variant = pre.get(mid)
		if not (pm_v is Dictionary):
			return false
		var pm: Dictionary = pm_v as Dictionary
		for ci in n_cls:
			var cid: String = cls_list[ci]
			if not m_cls.has(cid) or not pm.has(cid):
				return false
			var c_chk: Dictionary = m_cls[cid]
			if str(c_chk.get("kind", kind_of_class(cid))) != kind_list[cls_kind[ci]]:
				return false
		var xm_v: Variant = ins.get(mid)
		if not (xm_v is Dictionary):
			return false
		n_regions += ((xm_v as Dictionary).regions as Dictionary).size()
		if m.has("crafted"):
			if craft_meta.is_empty() or n_cc <= 0:
				return false
			var mc_cr: Variant = m.crafted
			if not (mc_cr is Dictionary) or (mc_cr as Dictionary).size() != n_cc:
				return false
			var mc_crd: Dictionary = mc_cr as Dictionary
			for cci in n_cc:
				var ccid: String = str(cc_list[cci])
				if not mc_crd.has(ccid):
					return false
				if str((mc_crd[ccid] as Dictionary).kind) != ck_names[cc_kind[cci]]:
					return false
			m_has_crafted[mi] = 1
			any_has_crafted = true
		else:
			m_has_crafted[mi] = 0

	var basket_arr: Array = cfg.demand.basket
	var tp_arr: Array = cfg.crafted.tp_by_realm
	var n_realms: int = basket_arr.size()
	if any_has_crafted and (n_realms <= 0 or tp_arr.size() < n_realms):
		return false

	# Pack per-kind config arrays (K=4; fresh from cfg so runtime tuning knobs stay live).
	var k_dk := PackedFloat64Array(); k_dk.resize(n_kinds)
	var k_s_cap := PackedFloat64Array(); k_s_cap.resize(n_kinds)
	var k_bmix := PackedFloat64Array(); k_bmix.resize(n_kinds)
	var k_p_max := PackedFloat64Array(); k_p_max.resize(n_kinds)
	var k_p_maxeff := PackedFloat64Array(); k_p_maxeff.resize(n_kinds)
	var k_p_min := PackedFloat64Array(); k_p_min.resize(n_kinds)
	var k_c_ref := PackedFloat64Array(); k_c_ref.resize(n_kinds)
	var k_eps := PackedFloat64Array(); k_eps.resize(n_kinds)
	var k_delta := PackedFloat64Array(); k_delta.resize(n_kinds)
	for ki in n_kinds:
		var ks: String = kind_list[ki]
		k_dk[ki] = float(cls_cfg.dk[ks])
		k_s_cap[ki] = float(cls_cfg.s_cap[ks])
		k_bmix[ki] = float(cls_cfg.bmix.get(ks, 0.0))
		k_p_max[ki] = float(cls_cfg.p_max[ks])
		k_p_maxeff[ki] = float(cls_cfg.p_maxeff[ks])
		k_p_min[ki] = float(cls_cfg.p_min[ks])
		k_c_ref[ki] = float(cls_cfg.c_ref[ks])
		k_eps[ki] = float(cls_cfg.eps[ks])
		k_delta[ki] = float(cls_cfg.delta[ks])

	# Pack per-(market, class) and per-(market, good) inputs into reusable static buffers.
	var mc_sz: int = n_markets * n_cls
	var mg_sz: int = n_markets * n_goods
	if _ne_mc_p_old.size() < mc_sz:
		_ne_mc_p_old.resize(mc_sz); _ne_mc_cover_old.resize(mc_sz); _ne_mc_stock_sh_old.resize(mc_sz)
		_ne_mc_d_min.resize(mc_sz); _ne_mc_bs.resize(mc_sz); _ne_mc_d_scale.resize(mc_sz)
		_ne_mc_s_pre.resize(mc_sz); _ne_mc_s_sh.resize(mc_sz); _ne_mc_d.resize(mc_sz)
		_ne_mc_craft_in.resize(mc_sz); _ne_mc_imp.resize(mc_sz); _ne_mc_exp.resize(mc_sz); _ne_mc_x_tot.resize(mc_sz)
	if _ne_mg_pool_old.size() < mg_sz:
		_ne_mg_pool_old.resize(mg_sz); _ne_mg_own.resize(mg_sz); _ne_mg_imp_g.resize(mg_sz); _ne_mg_bought.resize(mg_sz)
	_ne_mg_pool_old.fill(0.0)
	_ne_mg_own.fill(0.0)
	_ne_mg_imp_g.fill(0.0)
	_ne_mg_bought.fill(0.0)
	var mg_sold := PackedFloat64Array()
	var any_sold: bool = false
	var any_bought: bool = false

	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var pm: Dictionary = pre[str(m.id)]
		var m_cls: Dictionary = m.classes
		var mc_base: int = mi * n_cls
		var mg_base: int = mi * n_goods
		for ci in n_cls:
			var cid: String = cls_list[ci]
			var c: Dictionary = m_cls[cid]
			var pr: Dictionary = pm[cid]
			var idx: int = mc_base + ci
			_ne_mc_p_old[idx] = float(c.p)
			_ne_mc_cover_old[idx] = float(c.cover)
			_ne_mc_stock_sh_old[idx] = float(c.stock_sh)
			_ne_mc_d_min[idx] = float(c.d_min)
			_ne_mc_bs[idx] = float(c.bs)
			_ne_mc_d_scale[idx] = float(c.d_scale)
			_ne_mc_s_pre[idx] = float(pr.s)
			_ne_mc_s_sh[idx] = float(pr.s_sh)
			_ne_mc_d[idx] = float(pr.d)
			_ne_mc_craft_in[idx] = float(pr.get("craft_in", 0.0))
			_ne_mc_imp[idx] = float(pr.imp)
			_ne_mc_exp[idx] = float(pr.exp)
			_ne_mc_x_tot[idx] = float(pr.x_tot)
			var c_pool: Dictionary = c.pool
			for g in c_pool:
				var gi_v: Variant = good_to_gi.get(g)
				if gi_v == null or good_cls[int(gi_v)] != ci:
					return false
				_ne_mg_pool_old[mg_base + int(gi_v)] = float(c_pool[g])
			var pr_own: Dictionary = pr.own
			for g in pr_own:
				var gi_v: Variant = good_to_gi.get(g)
				if gi_v == null or good_cls[int(gi_v)] != ci:
					return false
				_ne_mg_own[mg_base + int(gi_v)] = float(pr_own[g])
			var pr_imp_g: Dictionary = pr.imp_g
			if not pr_imp_g.is_empty():
				for g in pr_imp_g:
					var gi_v: Variant = good_to_gi.get(g)
					if gi_v == null or good_cls[int(gi_v)] != ci:
						return false
					_ne_mg_imp_g[mg_base + int(gi_v)] = float(pr_imp_g[g])
			var pr_sold: Dictionary = pr.sold
			if not pr_sold.is_empty():
				if not any_sold:
					mg_sold.resize(mg_sz)
					mg_sold.fill(0.0)
					any_sold = true
				for g in pr_sold:
					var gi_v: Variant = good_to_gi.get(g)
					if gi_v == null or good_cls[int(gi_v)] != ci:
						return false
					mg_sold[mg_base + int(gi_v)] = float(pr_sold[g])
			var pr_bought: Dictionary = pr.bought
			if not pr_bought.is_empty():
				any_bought = true
				for g in pr_bought:
					var gi_v: Variant = good_to_gi.get(g)
					if gi_v == null or good_cls[int(gi_v)] != ci:
						return false
					var bv: float = float(pr_bought[g])
					if bv < 0.0:
						return false
					_ne_mg_bought[mg_base + int(gi_v)] = bv

	# Pack region arrays & remember region pointers for zero-lookup unpack.
	var rc_sz: int = n_regions * n_cls
	var rk_sz: int = n_regions * n_kinds
	if _ne_reg_market.size() < n_regions:
		_ne_reg_market.resize(n_regions)
		_ne_reg_acc.resize(n_regions)
		_ne_reg_has_trades.resize(n_regions)
	if _ne_reg_val_rc.size() < rc_sz:
		_ne_reg_val_rc.resize(rc_sz)
	if _ne_reg_need_rk.size() < rk_sz:
		_ne_reg_need_rk.resize(rk_sz)
	var reg_trade_buy := PackedFloat64Array()
	var reg_trade_sell := PackedFloat64Array()
	var any_reg_trades: bool = false
	var reg_rm_list: Array = []
	reg_rm_list.resize(n_regions)
	var reg_rec_list: Array = []
	reg_rec_list.resize(n_regions)
	var ri_cur: int = 0
	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var x: Dictionary = ins[str(m.id)]
		var x_regs: Dictionary = x.regions
		var x_reg_recs: Variant = x.get("reg_recs")
		var has_rrecs: bool = x_reg_recs is Dictionary
		var m_regs: Dictionary = m.regions
		for rid in x_regs:
			if not m_regs.has(rid):
				return false
			var rx: Dictionary = x_regs[rid]
			var rm: Dictionary = m_regs[rid]
			var r_v: Variant = (x_reg_recs as Dictionary).get(rid) if has_rrecs else null
			var r_rec: Dictionary = r_v as Dictionary if r_v != null else db.get_record("regions", str(rid))
			reg_rm_list[ri_cur] = rm
			reg_rec_list[ri_cur] = r_rec
			_ne_reg_market[ri_cur] = mi
			_ne_reg_acc[ri_cur] = float(rx.acc)
			var rx_val: Dictionary = rx.value
			var rx_need: Dictionary = rx.need
			var rc_base: int = ri_cur * n_cls
			for ci in n_cls:
				_ne_reg_val_rc[rc_base + ci] = float(rx_val[cls_list[ci]])
			var rk_base: int = ri_cur * n_kinds
			for ki in n_kinds:
				_ne_reg_need_rk[rk_base + ki] = float(rx_need[kind_list[ki]])
			var tr_v: Variant = rm.get("trades")
			if tr_v is Dictionary and not (tr_v as Dictionary).is_empty():
				_ne_reg_has_trades[ri_cur] = 1
				if not any_reg_trades:
					reg_trade_buy.resize(rc_sz)
					reg_trade_buy.fill(0.0)
					reg_trade_sell.resize(rc_sz)
					reg_trade_sell.fill(0.0)
					any_reg_trades = true
				var trades_d: Dictionary = tr_v as Dictionary
				for ci in n_cls:
					var tv_d: Variant = trades_d.get(cls_list[ci])
					if tv_d is Dictionary and not (tv_d as Dictionary).is_empty():
						reg_trade_buy[rc_base + ci] = float((tv_d as Dictionary).get("buy", 0.0))
						reg_trade_sell[rc_base + ci] = float((tv_d as Dictionary).get("sell", 0.0))
			else:
				_ne_reg_has_trades[ri_cur] = 0
			ri_cur += 1

	var params := {
		"n_markets": n_markets, "n_regions": n_regions, "n_classes": n_cls, "n_kinds": n_kinds, "n_goods": n_goods,
		"cls_kind": cls_kind, "good_cls": good_cls, "good_uval": good_uval, "reg_market": _ne_reg_market,
		"k_dk": k_dk, "k_s_cap": k_s_cap, "k_bmix": k_bmix, "k_p_max": k_p_max, "k_p_maxeff": k_p_maxeff,
		"k_p_min": k_p_min, "k_c_ref": k_c_ref, "k_eps": k_eps, "k_delta": k_delta,
		"c_short": float(cfg.price.c_short), "p_alpha": float(cfg.price.alpha),
		"dust": float(cfg.goods.dust), "pl_mem": float(cfg.local.pl_mem), "loc_band": float(cfg.local.loc_band),
		"mc_p_old": _ne_mc_p_old, "mc_cover_old": _ne_mc_cover_old, "mc_stock_sh_old": _ne_mc_stock_sh_old,
		"mc_d_min": _ne_mc_d_min, "mc_bs": _ne_mc_bs, "mc_d_scale": _ne_mc_d_scale,
		"mc_s_pre": _ne_mc_s_pre, "mc_s_sh": _ne_mc_s_sh, "mc_d": _ne_mc_d, "mc_craft_in": _ne_mc_craft_in,
		"mc_imp": _ne_mc_imp, "mc_exp": _ne_mc_exp, "mc_x_tot": _ne_mc_x_tot,
		"mg_pool_old": _ne_mg_pool_old, "mg_own": _ne_mg_own, "mg_imp_g": _ne_mg_imp_g,
		"reg_acc": _ne_reg_acc, "reg_val_rc": _ne_reg_val_rc, "reg_need_rk": _ne_reg_need_rk, "reg_has_trades": _ne_reg_has_trades,
	}
	if any_sold:
		params["mg_sold"] = mg_sold
	if any_bought:
		params["mg_bought"] = _ne_mg_bought
	if any_reg_trades:
		params["reg_trade_buy"] = reg_trade_buy
		params["reg_trade_sell"] = reg_trade_sell

	# Pack CraftEconomy.settle block when any market has crafted classes.
	var n_ck: int = ck_names.size()
	var ck_has_classes: PackedByteArray = craft_meta.get("ck_has_classes", PackedByteArray())
	if any_has_crafted:
		if _ne_prev_wsh.size() < n_goods:
			_ne_prev_wsh.resize(n_goods)
			_ne_prev_wsh_pres.resize(n_goods)
		if _ne_prev_wsh_ne.size() < n_cls:
			_ne_prev_wsh_ne.resize(n_cls)
		_ne_prev_wsh.fill(0.0)
		_ne_prev_wsh_pres.fill(0)
		_ne_prev_wsh_ne.fill(0)
		var prev_wsh_rec: Dictionary = db.get_record(TABLE, "mk_world_shares")
		for ci in n_cls:
			var wsh_rc: Variant = prev_wsh_rec.get(cls_list[ci])
			if wsh_rc is Dictionary and not (wsh_rc as Dictionary).is_empty():
				_ne_prev_wsh_ne[ci] = 1
				for g in wsh_rc as Dictionary:
					var gi_v: Variant = good_to_gi.get(g)
					if gi_v == null or good_cls[int(gi_v)] != ci:
						return false
					var gi_w: int = int(gi_v)
					_ne_prev_wsh[gi_w] = float((wsh_rc as Dictionary)[g])
					_ne_prev_wsh_pres[gi_w] = 1

		var ck_p_max := PackedFloat64Array(); ck_p_max.resize(n_ck)
		var ck_p_maxeff := PackedFloat64Array(); ck_p_maxeff.resize(n_ck)
		var ck_p_min := PackedFloat64Array(); ck_p_min.resize(n_ck)
		var ck_c_ref := PackedFloat64Array(); ck_c_ref.resize(n_ck)
		var ck_eps := PackedFloat64Array(); ck_eps.resize(n_ck)
		var ck_delta := PackedFloat64Array(); ck_delta.resize(n_ck)
		var ck_dk := PackedFloat64Array(); ck_dk.resize(n_ck)
		var ck_s_cap := PackedFloat64Array(); ck_s_cap.resize(n_ck)
		var ck_mil_mix := PackedFloat64Array(); ck_mil_mix.resize(n_ck)
		for cki in n_ck:
			var cks: String = ck_names[cki]
			ck_p_max[cki] = float(cls_cfg.p_max[cks])
			ck_p_maxeff[cki] = float(cls_cfg.p_maxeff[cks])
			ck_p_min[cki] = float(cls_cfg.p_min[cks])
			ck_c_ref[cki] = float(cls_cfg.c_ref[cks])
			ck_eps[cki] = float(cls_cfg.eps[cks])
			ck_delta[cki] = float(cls_cfg.delta[cks])
			ck_dk[cki] = float(cls_cfg.dk[cks])
			ck_s_cap[cki] = float(cls_cfg.s_cap[cks])
			ck_mil_mix[cki] = float(cfg.demand.mix.military.get(cks, 0.0))

		var basket_p := PackedFloat64Array(); basket_p.resize(n_realms)
		var tp_p := PackedInt32Array(); tp_p.resize(n_realms)
		for rl in n_realms:
			basket_p[rl] = float(basket_arr[rl])
			tp_p[rl] = int(tp_arr[rl])

		var heads_by_m: Dictionary = CraftEconomy.heads_by_market(db, heads_all, markets, n_realms)
		var mhr_sz: int = n_markets * n_realms
		if _ne_m_heads.size() < mhr_sz:
			_ne_m_heads.resize(mhr_sz)
			_ne_m_fill.resize(mhr_sz)
		if _ne_m_mil_spend.size() < n_markets:
			_ne_m_mil_spend.resize(n_markets)
		var mcc_sz: int = n_markets * n_cc
		if _ne_mcc_p_old.size() < mcc_sz:
			_ne_mcc_p_old.resize(mcc_sz); _ne_mcc_cover_old.resize(mcc_sz); _ne_mcc_stock_old.resize(mcc_sz)
			_ne_mcc_d_min.resize(mcc_sz); _ne_mcc_out.resize(mcc_sz); _ne_mcc_plan_old.resize(mcc_sz)
			_ne_mcc_plan_ref_old.resize(mcc_sz); _ne_mcc_fill_now.resize(mcc_sz)
		var mcc_pl_buy := PackedFloat64Array()
		var mcc_pl_sell := PackedFloat64Array()
		var any_pl_cr: bool = false

		for mi in n_markets:
			var m: Dictionary = markets[mi]
			var mh: Array = heads_by_m.get(str(m.id), [])
			var mf: Array = m.fill
			var mhb: int = mi * n_realms
			for rl in n_realms:
				_ne_m_heads[mhb + rl] = int(mh[rl]) if rl < mh.size() else 0
				_ne_m_fill[mhb + rl] = float(mf[rl]) if rl < mf.size() else 1.0
			_ne_m_mil_spend[mi] = float(mil_by_great.get(str(m.sect_id), 0.0))
			if m_has_crafted[mi] == 0:
				continue
			var m_cr: Dictionary = m.crafted
			var pl_d: Dictionary = m.get("player", {})
			var pl_b: Dictionary = pl_d.get("buy", {}) if not pl_d.is_empty() else {}
			var pl_s: Dictionary = pl_d.get("sell", {}) if not pl_d.is_empty() else {}
			var has_pl_m: bool = not pl_b.is_empty() or not pl_s.is_empty()
			if has_pl_m and not any_pl_cr:
				mcc_pl_buy.resize(mcc_sz); mcc_pl_buy.fill(0.0)
				mcc_pl_sell.resize(mcc_sz); mcc_pl_sell.fill(0.0)
				any_pl_cr = true
			var mcc_base: int = mi * n_cc
			for cci in n_cc:
				var ccid: String = str(cc_list[cci])
				var cc: Dictionary = m_cr[ccid]
				var idx: int = mcc_base + cci
				_ne_mcc_p_old[idx] = float(cc.p)
				_ne_mcc_cover_old[idx] = float(cc.cover)
				_ne_mcc_stock_old[idx] = float(cc.stock)
				_ne_mcc_d_min[idx] = float(cc.d_min)
				_ne_mcc_out[idx] = float(cc.get("out", 0.0))
				_ne_mcc_plan_old[idx] = float(cc.plan)
				_ne_mcc_plan_ref_old[idx] = float(cc.plan_ref)
				_ne_mcc_fill_now[idx] = float(cc.get("fill_now", 1.0))
				if has_pl_m:
					mcc_pl_buy[idx] = float(pl_b.get(ccid, 0.0))
					mcc_pl_sell[idx] = float(pl_s.get(ccid, 0.0))

		params["n_craft_classes"] = n_cc
		params["n_craft_kinds"] = n_ck
		params["n_groups"] = int(craft_meta.n_groups)
		params["n_realms"] = n_realms
		params["prev_world_shares"] = _ne_prev_wsh
		params["prev_wsh_present"] = _ne_prev_wsh_pres
		params["prev_wsh_cls_nonempty"] = _ne_prev_wsh_ne
		params["sc_sigma"] = float(cfg.goods.sigma)
		params["sc_eta"] = float(cfg.goods.eta)
		params["sc_wmin"] = float(cfg.goods.wsh_min)
		params["grp_offsets"] = craft_meta.grp_offsets
		params["grp_gi"] = craft_meta.grp_gi
		params["grp_inv_n"] = craft_meta.grp_inv_n
		params["cc_kind"] = cc_kind
		params["cc_tier"] = craft_meta.cc_tier
		params["cc_realm"] = craft_meta.cc_realm
		params["cc_rec_offsets"] = craft_meta.cc_rec_offsets
		params["rec_is_named"] = craft_meta.rec_is_named
		params["rec_share"] = craft_meta.rec_share
		params["rec_grp_idx"] = craft_meta.rec_grp_idx
		params["rec_ing_offsets"] = craft_meta.rec_ing_offsets
		params["rec_ing_gi"] = craft_meta.rec_ing_gi
		params["rec_ing_a"] = craft_meta.rec_ing_a
		params["ck_p_max"] = ck_p_max
		params["ck_p_maxeff"] = ck_p_maxeff
		params["ck_p_min"] = ck_p_min
		params["ck_c_ref"] = ck_c_ref
		params["ck_eps"] = ck_eps
		params["ck_delta"] = ck_delta
		params["ck_dk"] = ck_dk
		params["ck_s_cap"] = ck_s_cap
		params["ck_mil_mix"] = ck_mil_mix
		params["basket"] = basket_p
		params["tp_by_realm"] = tp_p
		params["bmix_pill"] = float(cls_cfg.bmix.get("pill", 0.0))
		params["goods_frac"] = float(cfg.demand.goods_frac)
		params["player_cap"] = float(cfg.shop.player_cap)
		params["cr_kappa"] = float(cfg.crafted.kappa)
		params["cr_lambda"] = float(cfg.crafted.lambda)
		params["cr_clo"] = float(cfg.crafted.c_lo)
		params["cr_phip"] = float(cfg.crafted.phi_p)
		params["cr_alphap"] = float(cfg.crafted.alpha_p)
		params["cr_deltap"] = float(cfg.crafted.delta_p)
		params["cr_fill_tol"] = float(cfg.crafted.fill_tol)
		params["cr_rho_ref"] = float(cfg.crafted.get("rho_ref", 0.0))
		params["m_heads"] = _ne_m_heads
		params["m_fill"] = _ne_m_fill
		params["m_mil_spend"] = _ne_m_mil_spend
		params["m_has_crafted"] = m_has_crafted
		params["mcc_p_old"] = _ne_mcc_p_old
		params["mcc_cover_old"] = _ne_mcc_cover_old
		params["mcc_stock_old"] = _ne_mcc_stock_old
		params["mcc_d_min"] = _ne_mcc_d_min
		params["mcc_out"] = _ne_mcc_out
		params["mcc_plan_old"] = _ne_mcc_plan_old
		params["mcc_plan_ref_old"] = _ne_mcc_plan_ref_old
		params["mcc_fill_now"] = _ne_mcc_fill_now
		if any_pl_cr:
			params["mcc_pl_buy"] = mcc_pl_buy
			params["mcc_pl_sell"] = mcc_pl_sell

	var res: Dictionary = _WorldSimBackend.step_economy_markets(params)
	if res.is_empty():
		return false

	# Unpack raw market classes, pools, crafted classes, region local prices, and world shares.
	var mc_p_new: PackedFloat64Array = res.mc_p_new
	var mc_cover_new: PackedFloat64Array = res.mc_cover_new
	var mc_s_new: PackedFloat64Array = res.mc_s_new
	var mc_d_new: PackedFloat64Array = res.mc_d_new
	var mc_stock_new: PackedFloat64Array = res.mc_stock_new
	var mc_stock_sh_new: PackedFloat64Array = res.mc_stock_sh_new
	var mc_short_new: PackedFloat64Array = res.mc_short_new
	var mg_pool_new: PackedFloat64Array = res.mg_pool_new
	var reg_p_loc_rc: PackedFloat64Array = res.reg_p_loc_rc
	var reg_p_loc_rk: PackedFloat64Array = res.reg_p_loc_rk
	var reg_d_r_rc: PackedFloat64Array = res.reg_d_r_rc
	var reg_tb_out: PackedFloat64Array = res.reg_trade_buy_out
	var reg_ts_out: PackedFloat64Array = res.reg_trade_sell_out
	var world_shares_new: PackedFloat64Array = res.world_shares_new
	var mcc_p_new: PackedFloat64Array = res.get("mcc_p_new", PackedFloat64Array())
	var mcc_cover_new: PackedFloat64Array = res.get("mcc_cover_new", PackedFloat64Array())
	var mcc_s_new: PackedFloat64Array = res.get("mcc_s_new", PackedFloat64Array())
	var mcc_d_new: PackedFloat64Array = res.get("mcc_d_new", PackedFloat64Array())
	var mcc_stock_new: PackedFloat64Array = res.get("mcc_stock_new", PackedFloat64Array())
	var mcc_plan_new: PackedFloat64Array = res.get("mcc_plan_new", PackedFloat64Array())
	var mcc_plan_ref_new: PackedFloat64Array = res.get("mcc_plan_ref_new", PackedFloat64Array())
	var mcc_fill_new: PackedFloat64Array = res.get("mcc_fill_new", PackedFloat64Array())
	var mck_p_kind: PackedFloat64Array = res.get("mck_p_kind", PackedFloat64Array())

	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var pm: Dictionary = pre[str(m.id)]
		var m_cls: Dictionary = m.classes
		var mc_base: int = mi * n_cls
		var mg_base: int = mi * n_goods
		for ci in n_cls:
			var cid: String = cls_list[ci]
			var c: Dictionary = m_cls[cid]
			var pr: Dictionary = pm[cid]
			var idx: int = mc_base + ci
			var new_pool := {}
			for gi in cls_goods_lists[ci] as PackedInt32Array:
				var pv: float = mg_pool_new[mg_base + gi]
				if pv > 0.0:
					new_pool[good_list[gi]] = pv
			c.pool = new_pool
			c.stock_sh = mc_stock_sh_new[idx]
			c.short = mc_short_new[idx]
			c.p = mc_p_new[idx]
			c.cover = mc_cover_new[idx]
			c.s = mc_s_new[idx]
			c.d = mc_d_new[idx]
			c.imp = float(pr.imp)
			c.exp = float(pr.exp)
			c.stock = mc_stock_new[idx]
		if any_has_crafted and m_has_crafted[mi] == 1:
			var m_cr: Dictionary = m.crafted
			var mcc_base: int = mi * n_cc
			for cci in n_cc:
				var cc: Dictionary = m_cr[cc_list[cci]]
				var idx: int = mcc_base + cci
				cc.p = mcc_p_new[idx]
				cc.cover = mcc_cover_new[idx]
				cc.s = mcc_s_new[idx]
				cc.d = mcc_d_new[idx]
				cc.stock = mcc_stock_new[idx]
				cc.plan = mcc_plan_new[idx]
				cc.plan_ref = mcc_plan_ref_new[idx]
				cc.fill = mcc_fill_new[idx]
		m["player_last"] = m.get("player", {})
		m["player"] = {}
		m.season = int(m.season) + 1

	for ri in n_regions:
		var mi: int = _ne_reg_market[ri]
		var rm: Dictionary = reg_rm_list[ri]
		var r_rec: Dictionary = reg_rec_list[ri]
		var rc_base: int = ri * n_cls
		var rk_base: int = ri * n_kinds
		var p_loc := {}
		var d_own := {}
		for ci in n_cls:
			var cid: String = cls_list[ci]
			p_loc[cid] = reg_p_loc_rc[rc_base + ci]
			d_own[cid] = reg_d_r_rc[rc_base + ci]
		for ki in n_kinds:
			if kind_has_classes[ki] == 1:
				p_loc[kind_list[ki]] = reg_p_loc_rk[rk_base + ki]
		if any_has_crafted and m_has_crafted[mi] == 1:
			var mcc_base: int = mi * n_cc
			for cci in n_cc:
				p_loc[cc_list[cci]] = mcc_p_new[mcc_base + cci]
			var mck_base: int = mi * n_ck
			for cki in n_ck:
				if ck_has_classes[cki] == 1:
					p_loc[ck_names[cki]] = mck_p_kind[mck_base + cki]
		rm["p_loc"] = p_loc
		rm["d_r"] = d_own
		rm["acc"] = _ne_reg_acc[ri]
		if _ne_reg_has_trades[ri] == 1:
			var trades_d: Dictionary = rm["trades"]
			for ci in n_cls:
				var cid_t: String = cls_list[ci]
				var tv_d: Variant = trades_d.get(cid_t)
				if tv_d is Dictionary and not (tv_d as Dictionary).is_empty():
					trades_d[cid_t] = {"buy": reg_tb_out[rc_base + ci], "sell": reg_ts_out[rc_base + ci]}
		r_rec["price_index"] = p_loc

	var wsh_out := {"id": "mk_world_shares"}
	for ci in n_cls:
		var sh := {}
		for gi in cls_goods_lists[ci] as PackedInt32Array:
			var wv: float = world_shares_new[gi]
			if wv > 0.0:
				sh[good_list[gi]] = wv
		wsh_out[cls_list[ci]] = sh
	db.put(TABLE, wsh_out)
	return true


# All markets' sect raw demand in ONE pass over active sects: {great_sect_id: {kind: base value}}.
# When [param out_mil_by_great] is a Dictionary, also fills `{great_sect_id: mil_spend_mean_sum}` for CraftEconomy.settle().
static func _all_sect_raw_demand(gd: GameData, db: WorldDB, out_mil_by_great: Variant = null) -> Dictionary:
	var cfg: Dictionary = gd.file(FILE)
	var mix: Dictionary = cfg.demand.mix
	var wmix: Dictionary = cfg.demand.wmix
	var gf: float = float(cfg.demand.goods_frac)
	var order_set := {}
	for k in cfg.classes.order:
		order_set[k] = true
	var fill_mil: bool = out_mil_by_great is Dictionary
	var mil_out: Dictionary = out_mil_by_great as Dictionary if fill_mil else {}
	var by_great := {}
	for s: Dictionary in db.all("sects"):
		if str(s.get("status", "")) != "active":
			continue
		var sid: String = str(s.id)
		var lord: String = str(s.get("lord_id", ""))
		var ms: float = SectEconomy.mil_spend_mean(s)
		if fill_mil and ms != 0.0:
			mil_out[sid] = float(mil_out.get(sid, 0.0)) + ms
			if lord != "" and lord != sid:
				mil_out[lord] = float(mil_out.get(lord, 0.0)) + ms
		var target: String = lord if lord != "" else sid
		var out_v: Variant = by_great.get(target)
		var out: Dictionary
		if out_v == null:
			out = {}
			by_great[target] = out
		else:
			out = out_v as Dictionary
		var sp_d: Dictionary = s.get("spend", {})
		for tr in sp_d:
			var mtr: Variant = mix.get(tr)
			if mtr is Dictionary:
				var sp_t: float = ms if str(tr) == "military" else float(sp_d[tr])
				if sp_t != 0.0:
					for k in mtr as Dictionary:
						if order_set.has(k):
							out[k] = float(out.get(k, 0.0)) + gf * sp_t * float((mtr as Dictionary)[k])
		var wd: float = float(s.get("works_due", 0.0))
		if wd != 0.0:
			for k in wmix:
				out[k] = float(out.get(k, 0.0)) + gf * wd * float(wmix[k])
	return by_great


# Rule 2: a region whose holder changed (Sects rules 17-18) joins the new holder's market this season, with its
# distance to the new hub (straight-line; the ground path is measured once at world generation); a fallen sect's
# market closes once it holds no region.
# Regional Economy Formula C's goods_frac term: the market's sects' (its great sect's and its vassals') track spending
# last season, met in goods, by each track's raw mix (Institutions herbs; Military ore and beast parts; Holdings and
# Trade ore). Military's crafted share goes to talismans and artifacts (CraftEconomy). {kind: base value}.
static func _sect_raw_demand(gd: GameData, db: WorldDB, m: Dictionary) -> Dictionary:
	var cfg: Dictionary = gd.file(FILE)
	var mix: Dictionary = cfg.demand.mix
	var gf: float = float(cfg.demand.goods_frac)
	var out := {}
	for s in db.all("sects"):
		if str(s.get("status", "")) != "active":
			continue
		if str(s.id) != str(m.sect_id) and str(s.get("lord_id", "")) != str(m.sect_id):
			continue
		for tr in s.get("spend", {}):
			for k in mix.get(tr, {}):
				if cfg.classes.order.has(k):
					var sp_t: float = SectEconomy.mil_spend_mean(s) if str(tr) == "military" else float(s.spend[tr])   # Formula C
					out[k] = float(out.get(k, 0.0)) + gf * sp_t * float(mix[tr][k])
		for k in cfg.demand.wmix:   # the works' upkeep, met in goods (Formula C's works_due · wmix)
			out[k] = float(out.get(k, 0.0)) + gf * float(s.get("works_due", 0.0)) * float(cfg.demand.wmix[k])
	return out


# Every good named in any of [param pools], sorted (market-id and good-id order keeps results bit-identical).
static func _goods(a: Dictionary, b: Dictionary, c: Dictionary = {}, d: Dictionary = {}) -> Array:
	var seen := {}
	for g in a:
		seen[g] = true
	for g in b:
		seen[g] = true
	for g in c:
		seen[g] = true
	for g in d:
		seen[g] = true
	var out: Array = seen.keys()
	out.sort()
	return out


static func _sync_regions(db: WorldDB, gd: GameData = null) -> void:
	var db_id: int = db.get_instance_id()
	var n_tbl: int = db.count(TABLE)
	var sc_v: Variant = _sync_cache.get(db_id)
	if sc_v is Array and int((sc_v as Array)[0]) == n_tbl:
		var sc: Array = sc_v as Array
		var clean: bool = true
		for re in sc[1] as Array:
			if str((re[0] as Dictionary).get("holder", "")) != str(re[1]):
				clean = false
				break
		if clean:
			for sr in sc[2] as Array:
				var sd: Dictionary = sr as Dictionary
				if str(sd.get("status", "")) != "active" or str(sd.get("kind", "")) != "great":
					clean = false
					break
		if clean:
			if gd != null:
				for m_c in _sorted_markets(db):
					if str(m_c.get("primary_market_place_id", "")) == "":
						Market.resolve_primary_market_place(gd, db, m_c, true)
			return
	var where := {}
	for m in _sorted_markets(db):
		for rid in m.regions.keys():
			where[rid] = str(m.id)
	var reg_snaps: Array = []
	var sect_snaps: Array = []
	var seen_sects := {}
	var dirty_primary := {}
	for r in db.all("regions"):
		var rid: String = str(r.id)
		var holder_s: String = str(r.get("holder", ""))
		reg_snaps.append([r, holder_s])
		var want: String = market_of_region(db, r)
		var have: String = str(where.get(rid, ""))
		if want != have:
			var entry := {"d": 0.0, "p_loc": {}}
			if have != "":
				var old: Dictionary = db.get_record(TABLE, have)
				entry = old.regions[rid]
				old.regions.erase(rid)
				dirty_primary[have] = true
			if want != "":
				var m: Dictionary = db.get_record(TABLE, want)
				entry["d"] = Vector2(float(r.centre_tile[0]), float(r.centre_tile[1])).distance_to(Vector2(float(m.hub_tile[0]), float(m.hub_tile[1])))
				entry["trades"] = {}
				m.regions[rid] = entry
				dirty_primary[want] = true
		if holder_s != "" and not seen_sects.has(holder_s):
			seen_sects[holder_s] = true
			var srec: Dictionary = db.get_record("sects", holder_s)
			if not srec.is_empty() and str(srec.get("kind", "")) == "great" and str(srec.get("status", "")) == "active":
				sect_snaps.append(srec)
	var removed_any: bool = false
	for m in _sorted_markets(db):
		if m.regions.is_empty():
			db.remove(TABLE, str(m.id))
			removed_any = true
		elif dirty_primary.has(str(m.id)) or str(m.get("primary_market_place_id", "")) == "":
			if gd != null:
				Market.resolve_primary_market_place(gd, db, m, true)
			else:
				m.erase("primary_market_place_id")
	if removed_any:
		_markets_cache.erase(db_id)
	_sync_cache[db_id] = [db.count(TABLE), reg_snaps, sect_snaps]


## The links between markets (rule 12): two markets whose territories border, or whose seats both hold a teleport
## array, with both sects at Trade 1 or more, Openness above 0 and not at war with each other. Each link has its hub
## distance (built once, [method build]) and whether it runs through the arrays. Sorted by (id_A, id_B).
static func links(gd: GameData, db: WorldDB) -> Array:
	var out: Array = []
	for l in db.get_record(TABLE, "mk_links").get("links", []):
		var a: Dictionary = db.get_record(TABLE, str(l.a))
		var b: Dictionary = db.get_record(TABLE, str(l.b))
		if a.is_empty() or b.is_empty():
			continue
		var sa: Dictionary = db.get_record("sects", str(a.sect_id))
		var sb: Dictionary = db.get_record("sects", str(b.sect_id))
		if str(sa.get("status", "")) != "active" or str(sb.get("status", "")) != "active":
			continue
		if int(sa.get("levels", {}).get("trade", 0)) < 1 or int(sb.get("levels", {}).get("trade", 0)) < 1:
			continue
		if _openness(sa) <= 0 or _openness(sb) <= 0:
			continue
		if Array(sa.get("wars", [])).has(str(sb.id)) or Array(sb.get("wars", [])).has(str(sa.id)):
			continue
		out.append(l)
	return out


# Sects rule 12's Openness dial (2, neutral, until the sects set their stance).
static func _openness(sect: Dictionary) -> int:
	return int(sect.get("dials", {}).get("openness", 2))


# Formula F over every open link, in (id_A, id_B) order, classes herb, ore, beast, special: goods flow from the cheaper
# market to the dearer, at most beta of the gap-closing amount, limited by the exporter's available stock (depleted as
# it exports), the link's capacity and the importer's commons pool; the importer's pool pays P_A · Q to the exporter's
# pool and tar · P_B · Q to its sect.
static func _flows(gd: GameData, db: WorldDB, money: MoneyLedger, pre: Dictionary) -> void:
	var cfg: Dictionary = gd.file(FILE)
	var d_reach_f: float = float(cfg.access.d_reach)
	var lam_road_f: float = float(cfg.access.lambda_road)
	var road_d_f: float = float(cfg.access.road_danger)
	var l_cfg: Dictionary = cfg.links
	var tau0_f: float = float(l_cfg.tau0)
	var tau_arr_f: float = float(l_cfg.tau_array)
	var tau_tile_f: float = float(l_cfg.tau_tile)
	var beta_f: float = float(l_cfg.beta)
	var c_short_f: float = float(cfg.price.c_short)
	var eps_map: Dictionary = cfg.classes.eps
	var pool_slots := {}   # sid -> [rec, field]
	var sect_slots := {}   # sid -> [rec, field]
	var market_cache := {} # mid -> [m, s, sa_id, tm, mil_f, open_v, tar_v, one_m_tar, wars_arr]
	for mid in pre:
		var m_r: Dictionary = db.get_record(TABLE, str(mid))
		if m_r.is_empty():
			continue
		var s_id: String = str(m_r.sect_id)
		var s_r: Dictionary = db.get_record("sects", s_id)
		if s_r.is_empty() or str(s_r.get("status", "")) != "active":
			continue
		var s_lv: Dictionary = s_r.get("levels", {})
		var tr_i: int = int(s_lv.get("trade", 0))
		if tr_i < 1:
			continue
		var op_i: int = _openness(s_r)
		if op_i <= 0:
			continue
		var tar_v: float = EconomyRules.tariff(cfg, op_i)
		var tr_eff: float = float(tr_i) + (GreatProjects.market_trade_equiv(gd, db, m_r) if db.count(GreatProjects.TABLE) > 0 else 0.0)
		market_cache[str(mid)] = [m_r, s_r, s_id, EconomyRules.trade_mult(cfg, tr_eff), float(s_lv.get("military", 0)), op_i, tar_v, 1.0 - tar_v, Array(s_r.get("wars", []))]
		pool_slots[s_id] = money.slot_of("pool:%s" % s_id)
		sect_slots[s_id] = money.slot_of("sect:%s" % s_id)
	var tot_link_goods: float = 0.0
	var tot_tariff: float = 0.0
	for l in db.get_record(TABLE, "mk_links").get("links", []):
		l["flow_ab"] = 0.0
		l["flow_ba"] = 0.0
		var la_id: String = str(l.a)
		var lb_id: String = str(l.b)
		var ca_info: Variant = market_cache.get(la_id)
		var cb_info: Variant = market_cache.get(lb_id)
		if ca_info == null or cb_info == null:
			continue
		var a_arr: Array = ca_info as Array
		var b_arr: Array = cb_info as Array
		var sa_id: String = a_arr[2]
		var sb_id: String = b_arr[2]
		if (a_arr[8] as Array).has(sb_id) or (b_arr[8] as Array).has(sa_id):
			continue
		var ma: Dictionary = a_arr[0]
		var mb: Dictionary = b_arr[0]
		var tm_a: float = float(a_arr[3])
		var tm_b: float = float(b_arr[3])
		var mil: float = (float(a_arr[4]) + float(b_arr[4])) * 0.5
		var l_d: float = float(l.d)
		var l_arr: bool = bool(l.get("array", false))
		var tm_avg: float = (tm_a + tm_b) * 0.5
		var reach: float = exp(-l_d / (d_reach_f * tm_avg))
		var safe: float = clampf(1.0 - lam_road_f * pow(road_d_f, mil) * (1.0 - reach), 0.0, 1.0)
		var cap_left: float = EconomyRules.link_capacity(cfg, tm_a, tm_b, safe)
		var tar_a: float = float(a_arr[6])
		var tar_b: float = float(b_arr[6])
		var one_m_tar_a: float = float(a_arr[7])
		var one_m_tar_b: float = float(b_arr[7])
		var tau_raw: float = tau0_f + (tau_arr_f if l_arr else tau_tile_f * l_d / tm_avg)
		if not l_arr and db.count(GreatProjects.TABLE) > 0:
			tau_raw *= GreatProjects.water_link_tau_mult(gd, db, la_id, lb_id)
		var one_p_tau: float = 1.0 + tau_raw
		var ma_cls: Dictionary = ma.classes
		var mb_cls: Dictionary = mb.classes
		var pre_a: Dictionary = pre[la_id]
		var pre_b: Dictionary = pre[lb_id]
		var pool_a_slot: Array = pool_slots[sa_id]
		var pool_b_slot: Array = pool_slots[sb_id]
		var sect_a_slot: Array = sect_slots[sa_id]
		var sect_b_slot: Array = sect_slots[sb_id]
		var flow_list: Array = []   # [k, a_is_lo: bool, q: float]
		var total: float = 0.0
		for k in ma_cls:
			if not mb_cls.has(k):
				continue
			var ca: Dictionary = ma_cls[k]
			var cb: Dictionary = mb_cls[k]
			var pa_f: float = float(ca.p)
			var pb_f: float = float(cb.p)
			var a_is_lo: bool = pb_f >= pa_f
			var p_lo: float = pa_f if a_is_lo else pb_f
			var p_hi: float = pb_f if a_is_lo else pa_f
			var gap: float = p_hi * (one_m_tar_b if a_is_lo else one_m_tar_a) - p_lo * one_p_tau
			if gap <= 0.0:
				continue
			var pre_lo_k: Dictionary = pre_a[k] if a_is_lo else pre_b[k]
			var av_lo: float = float(pre_lo_k.avail)
			if av_lo <= 0.0:
				continue
			var clo: Dictionary = ca if a_is_lo else cb
			var chi: Dictionary = cb if a_is_lo else ca
			var pre_hi_k: Dictionary = pre_b[k] if a_is_lo else pre_a[k]
			var d_min_hi: float = float(chi.d_min)
			var eps_k: float = float(eps_map[str(clo.get("kind", kind_of_class(k)))])
			var den: float = eps_k * (p_lo / (maxf(float(clo.cover), c_short_f) * maxf(float(pre_lo_k.d), d_min_hi)) + p_hi / (maxf(float(chi.cover), c_short_f) * maxf(float(pre_hi_k.d), d_min_hi)))
			var fq: float = minf(beta_f * (gap / den), av_lo)
			if fq > 0.0:
				flow_list.append([k, a_is_lo, fq])
				total += fq
		if total <= 0.0:
			continue
		var scale: float = 1.0 if total <= cap_left else cap_left / total
		for fl in flow_list:
			var q: float = float(fl[2]) * scale
			if q <= 0.0:
				continue
			var k: Variant = fl[0]
			var a_is_lo: bool = bool(fl[1])
			var c_lo: Dictionary = ma_cls[k] if a_is_lo else mb_cls[k]
			var c_hi: Dictionary = mb_cls[k] if a_is_lo else ma_cls[k]
			var p_a: float = float(c_lo.p)
			var p_b: float = float(c_hi.p)
			var tar: float = tar_b if a_is_lo else tar_a
			var sl_imp: Array = pool_b_slot if a_is_lo else pool_a_slot
			var sl_exp: Array = pool_a_slot if a_is_lo else pool_b_slot
			var sl_sect: Array = sect_b_slot if a_is_lo else sect_a_slot
			var can: float = float(sl_imp[0].get(sl_imp[1], 0.0)) if not sl_imp.is_empty() else 0.0
			var unit_cost: float = p_a + tar * p_b
			if can < q * unit_cost:   # a pool that cannot pay limits the flow (Formula H)
				q = can / maxf(unit_cost, 1e-9)
			if q <= 0.0:
				continue
			var pay_g: float = minf(maxf(0.0, p_a * q), can)
			if pay_g > 0.0 and not sl_imp.is_empty() and not sl_exp.is_empty():
				can -= pay_g
				sl_imp[0][sl_imp[1]] = can
				sl_exp[0][sl_exp[1]] = float(sl_exp[0].get(sl_exp[1], 0.0)) + pay_g
				tot_link_goods += pay_g
			if pay_g > 0.0:
				if a_is_lo:
					l["flow_ab"] = float(l["flow_ab"]) + pay_g
				else:
					l["flow_ba"] = float(l["flow_ba"]) + pay_g
			var pay_t: float = minf(maxf(0.0, tar * p_b * q), can)
			if pay_t > 0.0 and not sl_imp.is_empty() and not sl_sect.is_empty():
				can -= pay_t
				sl_imp[0][sl_imp[1]] = can
				sl_sect[0][sl_sect[1]] = float(sl_sect[0].get(sl_sect[1], 0.0)) + pay_t
				tot_tariff += pay_t
			c_hi["tariff_in"] = float(c_hi.get("tariff_in", 0.0)) + tar * p_b * q
			var p_lo_k: Dictionary = pre_a[k] if a_is_lo else pre_b[k]
			var p_hi_k: Dictionary = pre_b[k] if a_is_lo else pre_a[k]
			p_lo_k["avail"] = maxf(0.0, float(p_lo_k.avail) - q)
			p_lo_k["exp"] = float(p_lo_k.exp) + q
			p_hi_k["imp"] = float(p_hi_k.imp) + q
			var ex: Dictionary = p_lo_k.ex   # imports arrive split by the exporter's shares (Formula B)
			var ig: Dictionary = p_hi_k.imp_g
			for g in ex:
				var ex_v: float = float(ex[g])
				if ex_v > 0.0:
					ig[g] = float(ig.get(g, 0.0)) + q * ex_v
	if tot_link_goods > 0.0:
		money.book_moved("link_goods", tot_link_goods)
	if tot_tariff > 0.0:
		money.book_moved("tariff", tot_tariff)


# Formula L1 for every region of the market, and price_index = p_loc (rule 11). The player's trades count with
# memory pl_mem.
static func _local_prices(gd: GameData, db: WorldDB, m: Dictionary, x: Dictionary, tot_value: Dictionary, tot_d: Dictionary) -> void:
	var cfg: Dictionary = gd.file(FILE)
	var mem: float = float(cfg.local.pl_mem)
	var band: float = float(cfg.local.loc_band)
	var lo_f: float = 1.0 - band
	var hi_f: float = 1.0 + band
	var bmix_m: Dictionary = cfg.classes.bmix
	var eps_m: Dictionary = cfg.classes.eps
	var m_classes: Dictionary = m.classes
	var n_ci: int = m_classes.size()
	var ci_cid: PackedStringArray = _lp_ci_cid; _lp_ci_cid = PackedStringArray()
	var ci_kidx: PackedInt32Array = _lp_ci_kidx; _lp_ci_kidx = PackedInt32Array()
	var ci_p: PackedFloat64Array = _lp_ci_p; _lp_ci_p = PackedFloat64Array()
	var ci_inv_rho: PackedFloat64Array = _lp_ci_inv_rho; _lp_ci_inv_rho = PackedFloat64Array()
	var ci_bs: PackedFloat64Array = _lp_ci_bs; _lp_ci_bs = PackedFloat64Array()
	var ci_negeps: PackedFloat64Array = _lp_ci_negeps; _lp_ci_negeps = PackedFloat64Array()
	var ci_w: PackedFloat64Array = _lp_ci_w; _lp_ci_w = PackedFloat64Array()
	var ci_plo: PackedFloat64Array = _lp_ci_plo; _lp_ci_plo = PackedFloat64Array()
	var ci_phi: PackedFloat64Array = _lp_ci_phi; _lp_ci_phi = PackedFloat64Array()
	var k_names: PackedStringArray = _lp_k_names; _lp_k_names = PackedStringArray()
	var kw_num: PackedFloat64Array = _lp_kw_num; _lp_kw_num = PackedFloat64Array()
	var kw_den: PackedFloat64Array = _lp_kw_den; _lp_kw_den = PackedFloat64Array()
	var need_k: PackedFloat64Array = _lp_need_k; _lp_need_k = PackedFloat64Array()
	if ci_cid.size() < n_ci:
		ci_cid.resize(n_ci)
		ci_kidx.resize(n_ci)
		ci_p.resize(n_ci)
		ci_inv_rho.resize(n_ci)
		ci_bs.resize(n_ci)
		ci_negeps.resize(n_ci)
		ci_w.resize(n_ci)
		ci_plo.resize(n_ci)
		ci_phi.resize(n_ci)
	if k_names.size() < n_ci:
		k_names.resize(n_ci)
		kw_num.resize(n_ci)
		kw_den.resize(n_ci)
		need_k.resize(n_ci)
	var k_to_idx := {}
	var n_k: int = 0
	var ci_i: int = 0
	for cid in m_classes:
		var c: Dictionary = m_classes[cid]
		var k: String = str(c.get("kind", kind_of_class(cid)))
		var ki_v: Variant = k_to_idx.get(k)
		var ki: int
		if ki_v != null:
			ki = int(ki_v)
		else:
			ki = n_k
			k_to_idx[k] = ki
			k_names[ki] = k
			n_k += 1
		var cp: float = float(c.p)
		var tv: float = float(tot_value[cid])
		var td: float = float(tot_d[cid])
		var rho: float = 1.0 if tv <= 0.0 or td <= 0.0 else tv / td
		ci_cid[ci_i] = str(cid)
		ci_kidx[ci_i] = ki
		ci_p[ci_i] = cp
		ci_inv_rho[ci_i] = 1.0 / maxf(rho, 1e-9)
		ci_bs[ci_i] = float(c.bs) * float(c.d_scale) * float(bmix_m.get(k, 0.0))
		ci_negeps[ci_i] = -float(eps_m[k])
		ci_w[ci_i] = maxf(float(c.d), 1e-6)
		ci_plo[ci_i] = cp * lo_f
		ci_phi[ci_i] = cp * hi_f
		ci_i += 1
	var x_reg_recs: Variant = x.get("reg_recs")
	var has_rrecs: bool = x_reg_recs is Dictionary
	for rid in x.regions:
		var rx: Dictionary = x.regions[rid]
		var rx_val: Dictionary = rx.value
		var rx_need: Dictionary = rx.need
		for ki in n_k:
			need_k[ki] = float(rx_need[k_names[ki]])
			kw_num[ki] = 0.0
			kw_den[ki] = 0.0
		var acc_r: float = float(rx.acc)
		var one_m_acc: float = 1.0 - acc_r
		var rm: Dictionary = m.regions[rid]
		var tr_v: Variant = rm.get("trades")
		var has_trades: bool = tr_v is Dictionary and not (tr_v as Dictionary).is_empty()
		var trades: Dictionary = tr_v as Dictionary if has_trades else {}
		var p_loc := {}
		var d_own := {}
		for i in n_ci:
			var cid: String = ci_cid[i]
			var ki: int = ci_kidx[i]
			var cp: float = ci_p[i]
			var d_r: float = ci_bs[i] * need_k[ki]
			d_own[cid] = d_r
			var lp: float
			if not has_trades and one_m_acc == 0.0:
				lp = snappedf(clampf(cp, ci_plo[i], ci_phi[i]), 0.000001)
			else:
				var sell_pl: float = 0.0
				var buy_pl: float = 0.0
				if has_trades:
					var tv_d: Variant = trades.get(cid)
					if tv_d is Dictionary and not (tv_d as Dictionary).is_empty():
						var td_d: Dictionary = tv_d as Dictionary
						sell_pl = float(td_d.get("sell", 0.0))
						buy_pl = float(td_d.get("buy", 0.0))
						trades[cid] = {"buy": buy_pl * mem, "sell": sell_pl * mem}
				var bal: float = ((float(rx_val[cid]) + sell_pl + 1.0) / (d_r + buy_pl + 1.0)) * ci_inv_rho[i]
				lp = snappedf(clampf(cp * pow(bal, ci_negeps[i] * one_m_acc), ci_plo[i], ci_phi[i]), 0.000001)
			p_loc[cid] = lp
			var w: float = ci_w[i]
			kw_num[ki] += w * lp
			kw_den[ki] += w
		for ki in n_k:
			if kw_den[ki] > 0.0:
				p_loc[k_names[ki]] = snappedf(kw_num[ki] / maxf(kw_den[ki], 1e-12), 0.000001)
		rm["p_loc"] = p_loc
		rm["d_r"] = d_own
		rm["acc"] = acc_r
		if has_trades:
			rm["trades"] = trades
		var r_v: Variant = (x_reg_recs as Dictionary).get(rid) if has_rrecs else null
		var r: Dictionary = r_v as Dictionary if r_v != null else db.get_record("regions", rid)
		r["price_index"] = p_loc
	_lp_ci_cid = ci_cid; _lp_ci_kidx = ci_kidx; _lp_ci_p = ci_p; _lp_ci_inv_rho = ci_inv_rho
	_lp_ci_bs = ci_bs; _lp_ci_negeps = ci_negeps; _lp_ci_w = ci_w; _lp_ci_plo = ci_plo; _lp_ci_phi = ci_phi
	_lp_k_names = k_names; _lp_kw_num = kw_num; _lp_kw_den = kw_den; _lp_need_k = need_k


## Trade Goods Formula D: the scarcity factor of good [param good] in market [param mid]'s class pool (1 for a class
## with no composition, or a good of no raw class).
static func scarcity_factor(gd: GameData, db: WorldDB, mid: String, good: String) -> float:
	var m: Dictionary = db.get_record(TABLE, mid)
	var cid: String = class_of(gd, good)
	if m.is_empty() or not m.classes.has(cid):
		return 1.0
	var wsh: Dictionary = db.get_record(TABLE, "mk_world_shares").get(cid, {})
	if wsh.is_empty() or not wsh.has(good):
		return 1.0
	var v := {}
	for g in wsh:
		v[g] = TradeGoods.unit_value(gd, str(g))
	return float(TradeGoods.scarcity(gd.file(FILE), m.classes[cid].pool, wsh, v).get(good, 1.0))


# Formula D's world shares of each good in its class, summed in market-id order after every market's Formula B.
static func _world_shares(db: WorldDB, markets: Array = []) -> void:
	if markets.is_empty():
		markets = _sorted_markets(db)
	var tot := {}
	for m in markets:
		var m_cls: Dictionary = m.classes
		for cid in m_cls:
			var tot_c_v: Variant = tot.get(cid)
			var tot_c: Dictionary
			if tot_c_v == null:
				tot_c = {}
				tot[cid] = tot_c
			else:
				tot_c = tot_c_v as Dictionary
			var c_pool: Dictionary = (m_cls[cid] as Dictionary).pool
			for g in c_pool:
				tot_c[g] = float(tot_c.get(g, 0.0)) + float(c_pool[g])
	var out := {"id": "mk_world_shares"}
	for cid in tot:
		var tot_c: Dictionary = tot[cid]
		var s: float = 0.0
		for g in tot_c:
			s += float(tot_c[g])
		var sh := {}
		var inv_s: float = 1.0 / s if s > 0.0 else 0.0
		for g in tot_c:
			sh[g] = float(tot_c[g]) * inv_s
		out[cid] = sh
	db.put(TABLE, out)


## The local price of class or kind [param k] in region [param region_id] (1.0 before its market has ticked; rule 11).
static func local_price(db: WorldDB, region_id: String, k: String) -> float:
	return float(db.get_record("regions", region_id).get("price_index", {}).get(k, 1.0))


## Records the player's trade of [param value] base value of class [param k] in a region (rule 16, Formula L1's
## buy_pl / sell_pl and Formula G's P_eff): [param buy] true for a purchase.
static func record_player_trade(gd: GameData, db: WorldDB, region_id: String, k: String, value: float, buy: bool, good: String = "") -> void:
	var r: Dictionary = db.get_record("regions", region_id)
	var mid: String = market_of_region(db, r)
	if mid == "":
		return
	var m: Dictionary = db.get_record(TABLE, mid)
	var side: String = "buy" if buy else "sell"
	if not m.player.has(side):
		m.player[side] = {}
	m.player[side][k] = float(m.player[side].get(k, 0.0)) + value
	if good != "":   # the good itself enters or leaves the class pool (Formula B's sell_pl / buy_pl)
		var gk: String = "bought_g" if buy else "sold_g"
		if not m.player.has(gk):
			m.player[gk] = {}
		if not m.player[gk].has(k):
			m.player[gk][k] = {}
		m.player[gk][k][good] = float(m.player[gk][k].get(good, 0.0)) + value
	var rm: Dictionary = m.regions.get(region_id, {})
	if rm.is_empty():
		return
	if not rm.has("trades"):
		rm["trades"] = {}
	if not rm.trades.has(k):
		rm.trades[k] = {"buy": 0.0, "sell": 0.0}
	rm.trades[k][side] = float(rm.trades[k][side]) + value


static func _sorted_markets(db: WorldDB) -> Array:
	var db_id: int = db.get_instance_id()
	var n_tbl: int = db.count(TABLE)
	var hit: Variant = _markets_cache.get(db_id)
	if hit is Array and int((hit as Array)[0]) == n_tbl:
		return (hit as Array)[1] as Array
	var ms: Array = db.find(TABLE, func(x): return str(x.id).begins_with("mk:"))
	ms.sort_custom(func(a, b): return str(a.id) < str(b.id))
	_markets_cache[db_id] = [n_tbl, ms]
	return ms
