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
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
const _FastHelpers := preload("res://src/gameplay/economy/auction_fast_helpers.gd")
const _EconFast := preload("res://src/gameplay/economy/economy_fast_helpers.gd")

static var _kind_cache: Dictionary = {}
static var _class_cache: Dictionary = {}
static var _native_econ_meta_cache: Dictionary = {}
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
static var _region_neighbours_cache: Dictionary = {}
static var _wset_cache: Dictionary = {}
static var _wset_places_cache: Dictionary = {}
static var _provs_by_reg_cache: Dictionary = {}
static var _place_region_cache: Dictionary = {}
static var _markets_cache: Dictionary = {}
static var _sync_cache: Dictionary = {}
static var _compose_keys_cache: Dictionary = {}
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


## The kind (raw class) of good [param good_id].
static func kind_of(gd: GameData, good_id: String) -> String:
	var gid: int = gd.get_instance_id()
	var sub: Dictionary = _kind_cache[gid] if _kind_cache.has(gid) else {}
	if not _kind_cache.has(gid):
		_kind_cache[gid] = sub
	var hit: Variant = sub.get(good_id)
	if hit != null:
		return str(hit)
	var k: String = (
		"herb"
		if not gd.herb(good_id).is_empty()
		else str(gd.file(MapProduction.DATA_FILE).get("resource_kind", {}).get(good_id, "ore"))
	)
	sub[good_id] = k
	return k


## The raw class of good [param good_id] (Trade Goods rule 8a).
static func class_of(gd: GameData, good_id: String) -> String:
	var gid: int = gd.get_instance_id()
	var sub: Dictionary = _class_cache[gid] if _class_cache.has(gid) else {}
	if not _class_cache.has(gid):
		_class_cache[gid] = sub
	var hit: Variant = sub.get(good_id)
	if hit != null:
		return str(hit)
	var c: String = TradeGoods.class_of(gd, good_id, kind_of(gd, good_id))
	sub[good_id] = c
	return c


static func _zero_heads(n: int) -> Array:
	var out: Array = []
	out.resize(maxi(0, n))
	out.fill(0)
	return out


static func _inc_head(heads_by_region: Dictionary, rid: String, rl: int, init_sz: int) -> void:
	var hr: Variant = heads_by_region.get(rid)
	if hr == null:
		hr = _zero_heads(maxi(init_sz, rl + 1))
		heads_by_region[rid] = hr
	var arr: Array = hr as Array
	if rl >= arr.size():
		var old_sz: int = arr.size()
		arr.resize(rl + 1)
		for zi in range(old_sz, arr.size()):
			arr[zi] = 0
	arr[rl] = int(arr[rl]) + 1


static func _prune_gd_cache(cache: Dictionary, limit: int) -> void:
	if cache.size() < limit:
		return
	var dead: Array = []
	for k in cache:
		if not is_instance_id_valid(int(k)):
			dead.append(k)
	for k in dead:
		cache.erase(k)
	if cache.size() >= limit:
		cache.clear()


## Invalidates the cached per-WorldDB regional settlement-weight (`W_set`) map for [param db].
static func invalidate_wset(db: WorldDB) -> void:
	_wset_cache.erase(db.get_instance_id())


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_FastHelpers.evict_db_cache(db_id)
	for c in [
		_wset_cache,
		_wset_places_cache,
		_provs_by_reg_cache,
		_place_region_cache,
		_markets_cache,
		_sync_cache,
		_compose_keys_cache
	]:
		c.erase(db_id)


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
	var mp_f: Dictionary = gd.file(MapProduction.DATA_FILE)
	var rk: Dictionary = mp_f.get("resource_kind", {})
	var ore_vals: Array = mp_f.get("ore_by_element", {}).values()
	for m in gd.materials():
		var mid: String = str(m.id)
		var k: String = str(rk.get(mid, ""))
		if k == "" and (mid in ore_vals or mid == "tu_kim_sa"):
			k = "ore"
		if k != "" and k != "linh_thach":
			seen[TradeGoods.class_of(gd, mid, k)] = true
	var out: Array = []
	for k in cfg.classes.order:
		for b in [1, 2, 3]:
			var ck: String = "%s%d" % [k, b]
			if seen.has(ck):
				out.append(ck)
	return out


## The market id of a sect id.
static func market_id(sect_id: String) -> String:
	return "mk:%s" % sect_id


## The market a region belongs to ("" when its holder is no active great sect).
## Promoted Tier-2 Great Sects without a standalone `mk:<sid>` market stay attached to their
## hosting or nearest active continental market so regions never orphan or dereference `{}`.
static func market_of_region(db: WorldDB, region: Dictionary) -> String:
	var s: Dictionary = db.get_record("sects", str(region.get("holder", "")))
	if not s.is_empty() and str(s.get("kind", "")) == "great" and str(s.get("status", "")) == "active":
		var mid: String = market_id(str(s.id))
		if db.has_record(TABLE, mid):
			return mid
		var rid: String = str(region.get("id", ""))
		if rid != "":
			for m in _sorted_markets(db):
				if (m.get("regions", {}) as Dictionary).has(rid):
					return str(m.id)
		var best_mid: String = ""
		var best_d: float = INF
		var r_tile: Array = Array(region.get("centre_tile", [0, 0]))
		var rx: float = float(r_tile[0]) if r_tile.size() >= 1 else 0.0
		var ry: float = float(r_tile[1]) if r_tile.size() >= 2 else 0.0
		for cand_m in _sorted_markets(db):
			var ht: Array = Array(cand_m.get("hub_tile", [0, 0]))
			var hx: float = float(ht[0]) if ht.size() >= 1 else 0.0
			var hy: float = float(ht[1]) if ht.size() >= 2 else 0.0
			var d2: float = (rx - hx) * (rx - hx) + (ry - hy) * (ry - hy)
			if d2 < best_d:
				best_d = d2
				best_mid = str(cand_m.id)
		return best_mid if best_mid != "" else mid
	return ""


## Creates the markets (rule 1), works out each region's distance to its market's hub, and calibrates each class's
## demand scale and starting stock so the no-shock world is at rest at P = 1 (Formula C's calibration, Formula D's
## starting stock).
static func build(gd: GameData, db: WorldDB, grid: TravelGrid = null) -> void:
	var cids: Array = class_ids(gd)
	for s in db.find(
		"sects", func(x): return str(x.get("kind", "")) == "great" and str(x.get("status", "")) == "active"
	):
		var hub: Dictionary = db.get_record("places", str(s.get("hq_place_id", "")))
		var classes := {}
		for cid in cids:
			classes[cid] = {
				"kind": kind_of_class(cid),
				"p": 1.0,
				"stock": 0.0,
				"stock_sh": 0.0,
				"pool": {},
				"s": 0.0,
				"d": 0.0,
				"cover": 0.0,
				"short": 0.0,
				"d_scale": 1.0,
				"d_min": 1.0,
				"bs": 1.0
			}
		db.put(
			TABLE,
			{
				"id": market_id(str(s.id)),
				"sect_id": str(s.id),
				"hub_place_id": str(hub.get("id", "")),
				"hub_tile": hub.get("tile", [0, 0]),
				"classes": classes,
				"regions": {},
				"fill": [1.0, 1.0, 1.0, 1.0, 1.0],
				"player": {},
				"season": 0
			}
		)
	for r in db.all("regions"):
		var mid: String = market_of_region(db, r)
		if mid != "":
			var m: Dictionary = db.get_record(TABLE, mid)
			m.regions[str(r.id)] = {"d": _hub_distance(r, m, grid), "p_loc": {}}
	for m in _sorted_markets(db):
		Market.resolve_primary_market_place(gd, db, m, true)
	_build_links(gd, db, grid)
	_calibrate(gd, db)
	_world_shares(db)
	_quantize_market_prices(db, _sorted_markets(db), float(gd.file(FILE).local.loc_band))
	_sync_sect_price_indices(db)
	snapshot_pool_starts(db)


## Quantizes a price index / market price float to 4 decimal places (`round(v * 10000.0) / 10000.0`)
## so in-memory floats and JSON-reloaded floats remain 100% bit-identical across save/reload/continue.
static func _quantize_price_index(v: float) -> float:
	return round(v * 10000.0) / 10000.0


## Quantizes a market state / pool / plan float to 6 decimal places (`round(v * 1e6) / 1e6`) so
## IEEE-754 1-ULP noise and `~1e-13` residual pool dust never diverge across JSON save/reload/continue.
static func _quantize_f6(v: float) -> float:
	var q: float = round(v * 1000000.0) / 1000000.0
	return 0.0 if absf(q) < 1e-9 else q


## Quantizes each sect's cumulative track `invested` floats to 4 decimal places so IEEE-754
## 1-ULP noise from `SectEconomy.total_cost` (`1999.9999999999998` vs JSON `2000.0`) never flips
## equal-track tie-breaking across `save -> reload -> continue` (zero MoneyLedger impact).
static func _quantize_sect_investments(db: WorldDB) -> void:
	if db == null:
		return
	var sects_tbl: Dictionary = db.table_view("sects")
	for sv in sects_tbl.values():
		if not (sv is Dictionary):
			continue
		var s: Dictionary = sv as Dictionary
		var inv_v: Variant = s.get("invested", null)
		if inv_v is Dictionary:
			var inv: Dictionary = inv_v as Dictionary
			for tk in inv.keys():
				inv[tk] = _quantize_price_index(float(inv[tk]))


## Quantizes all persisted region `price_index` / `p_loc` dictionaries and market class/crafted state
## at write time across both the native and GDScript economy paths (preserving 100% Native <-> GDScript parity).
static func _quantize_market_prices(db: WorldDB, markets: Array, loc_band: float = -1.0) -> void:
	_quantize_sect_investments(db)
	for m_v in markets:
		if not (m_v is Dictionary):
			continue
		var m: Dictionary = m_v as Dictionary
		var m_cls_v: Variant = m.get("classes", null)
		if m_cls_v is Dictionary:
			for c_v in (m_cls_v as Dictionary).values():
				if c_v is Dictionary:
					var c: Dictionary = c_v as Dictionary
					c["p"] = _quantize_price_index(float(c.get("p", 1.0)))
					for fk in ["stock", "stock_sh", "cover", "short", "s", "d", "imp", "exp", "d_scale", "d_min", "bs"]:
						if c.has(fk):
							c[fk] = _quantize_f6(float(c[fk]))
					var pool_v: Variant = c.get("pool", null)
					if pool_v is Dictionary:
						var pool_d: Dictionary = pool_v as Dictionary
						var drop_g: Array = []
						for gk in pool_d.keys():
							var qv: float = _quantize_f6(float(pool_d[gk]))
							if qv <= 0.0:
								drop_g.append(gk)
							else:
								pool_d[gk] = qv
						for dg in drop_g:
							pool_d.erase(dg)
		var m_cr_v: Variant = m.get("crafted", null)
		if m_cr_v is Dictionary:
			for cc_v in (m_cr_v as Dictionary).values():
				if cc_v is Dictionary:
					var cc: Dictionary = cc_v as Dictionary
					cc["p"] = _quantize_price_index(float(cc.get("p", 1.0)))
					for cfk in ["cover", "stock", "s", "d", "plan", "plan_ref", "fill"]:
						if cc.has(cfk):
							cc[cfk] = _quantize_f6(float(cc[cfk]))
		var m_regs_v: Variant = m.get("regions", null)
		if m_regs_v is Dictionary:
			var m_regs: Dictionary = m_regs_v as Dictionary
			for rid in m_regs:
				var rm_v: Variant = m_regs[rid]
				if not (rm_v is Dictionary):
					continue
				var rm: Dictionary = rm_v as Dictionary
				if rm.has("acc"):
					rm["acc"] = _quantize_f6(float(rm["acc"]))
				var pl_v: Variant = rm.get("p_loc", null)
				if pl_v is Dictionary:
					_EconFast.quantize_local_prices(pl_v as Dictionary, m_cls_v, loc_band)
				var r_rec: Dictionary = db.peek_record("regions", str(rid))
				if not r_rec.is_empty():
					var rpi_v: Variant = r_rec.get("price_index", null)
					if rpi_v is Dictionary and not is_same(rpi_v, pl_v):
						_EconFast.quantize_local_prices(rpi_v as Dictionary, m_cls_v, loc_band)


## Snapshots each market's current commons-pool balance into `m["pool_start_of_season"]`
## (market.md Rule 10 Ch. 2A, Formula F6, AC-MK-12b). Called strictly after both
## `WorldBuilder._step_money()` and `WorldEconomy.build()`, and at the end of `WorldMoney.season()`.
static func snapshot_pool_starts(db: WorldDB, money: MoneyLedger = null, markets: Array = []) -> void:
	_quantize_sect_investments(db)
	for m in markets if not markets.is_empty() else _sorted_markets(db):
		var pool_id: String = "pool:%s" % str(m.sect_id)
		m["pool_start_of_season"] = (
			money.balance(pool_id)
			if money != null
			else (
				float(db.get_record(MoneyLedger.TABLE, pool_id).get("balance", 0.0))
				if db.has_record(MoneyLedger.TABLE, pool_id)
				else 0.0
			)
		)


static func _region_neighbours_for(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var cont_src: Dictionary = gd.file(ContinentData.DATA_FILE)
	var hit: Variant = _region_neighbours_cache.get(gid, null)
	if hit is Dictionary and is_same(instance_from_id(gid), gd) and is_same((hit as Dictionary).src, cont_src):
		return (hit as Dictionary).adj as Dictionary
	var adj: Dictionary = {}
	var raw_regions: Variant = cont_src.get("regions", null)
	if raw_regions is Array:
		for r in raw_regions as Array:
			if not (r is Dictionary) or not (r as Dictionary).has("id"):
				continue
			var rd: Dictionary = r as Dictionary
			var nbs := PackedInt32Array()
			var raw_nbs: Variant = rd.get("neighbours", null)
			if raw_nbs is Array:
				nbs.resize((raw_nbs as Array).size())
				var ni: int = 0
				for nb in raw_nbs as Array:
					if nb is Dictionary and (nb as Dictionary).has("region"):
						nbs[ni] = int((nb as Dictionary)["region"])
						ni += 1
				if ni < nbs.size():
					nbs.resize(ni)
			adj[int(rd["id"])] = nbs
	_prune_gd_cache(_region_neighbours_cache, 16)
	_region_neighbours_cache[gid] = {"src": cont_src, "adj": adj}
	return adj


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
		for nb_cid in reg_neighbors[cid] as PackedInt32Array:
			var b: String = str(cid_market.get(nb_cid, ""))
			if b != "" and a != b:
				border["%s|%s" % ([a, b] if a < b else [b, a])] = true
	var out: Array = []
	for i in markets.size():
		for j in range(i + 1, markets.size()):
			var a: Dictionary = markets[i]
			var b: Dictionary = markets[j]
			var road: bool = border.has("%s|%s" % [a.id, b.id])
			if not road and not (arrays.has(str(a.id)) and arrays.has(str(b.id))):
				continue
			out.append(
				{
					"a": str(a.id),
					"b": str(b.id),
					"d": _hub_distance({"centre_tile": a.hub_tile}, b, grid),
					"array": not road,
					"flow_ab": 0.0,
					"flow_ba": 0.0
				}
			)
	db.put(TABLE, {"id": "mk_links", "links": out})


static func _hub_distance(region: Dictionary, market: Dictionary, grid: TravelGrid) -> float:
	var a := Vector2i(int(region.centre_tile[0]), int(region.centre_tile[1]))
	var b := Vector2i(int(market.hub_tile[0]), int(market.hub_tile[1]))
	if grid != null:
		var steps: int = grid.ground_step_distance(a, b)
		if steps >= 0:
			return float(steps)
	return Vector2(a).distance_to(Vector2(b))


static func _market_region_maps(markets: Array) -> Array:
	var region_market := {}
	var region_msect := {}
	for m in markets:
		var mid: String = str(m.id)
		var msid: String = str(m.sect_id)
		for rid in m.regions:
			region_market[rid] = mid
			region_msect[rid] = msid
	return [region_market, region_msect]


## Lightweight market topology index when caller already has [param heads_by_region] (zero 5,000-person scan).
static func build_market_index(
	db: WorldDB, heads_by_region: Dictionary, sect_realm_counts: Dictionary = {}, markets: Array = []
) -> Dictionary:
	if markets.is_empty():
		markets = _sorted_markets(db)
	var rm: Array = _market_region_maps(markets)
	return {
		"markets": markets,
		"place_region": place_region_map(db),
		"region_market": rm[0],
		"region_msect": rm[1],
		"heads_by_region": heads_by_region,
		"sect_realm_counts": sect_realm_counts,
		"fused_only": true
	}


## Shared single-pass seasonal index over places and living people for BOTH WorldEconomy.season and WorldMoney.season.
## Eliminates scanning 5,000+ living people and 1,500+ places twice in S7.
static func build_season_index(db: WorldDB, markets: Array = [], n_realms: int = 0) -> Dictionary:
	if markets.is_empty():
		markets = _sorted_markets(db)
	var rm: Array = _market_region_maps(markets)
	var region_market: Dictionary = rm[0]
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
			_inc_head(heads_by_region, rid, rl, init_sz)
		if bool(p.get("is_player", false)):
			continue
		var mid: String = str(region_market.get(rid, ""))
		if mid != "":
			if not by_market.has(mid):
				by_market[mid] = [p]
			else:
				(by_market[mid] as Array).append(p)
		var sid: String = str(p.get("sect_id", ""))
		if sid != "":
			if not by_sect.has(sid):
				by_sect[sid] = [p]
			else:
				(by_sect[sid] as Array).append(p)
	return {
		"markets": markets,
		"place_region": place_region,
		"region_market": region_market,
		"region_msect": rm[1],
		"heads_by_region": heads_by_region,
		"by_market": by_market,
		"by_sect": by_sect
	}


static func _register_input_good(
	gd: GameData, gm_bundle: Dictionary, g: String, m_classes: Dictionary, st: Dictionary
) -> int:
	var gi: int = Provinces._register_good(gd, gm_bundle, g)
	st.gi_to_good = gm_bundle.gi_to_good
	st.gi_to_ci = gm_bundle.gi_to_ci
	st.cls_names = gm_bundle.cls_names
	var new_ng: int = (st.gi_to_good as PackedStringArray).size()
	if new_ng > int(st.n_goods):
		var old_ng: int = int(st.n_goods)
		st.n_goods = new_ng
		var rg_flat: PackedFloat64Array = st.rg_flat
		if rg_flat.size() < new_ng:
			rg_flat.resize(new_ng)
		for z in range(old_ng, new_ng):
			rg_flat[z] = 0.0
		st.rg_flat = rg_flat
	var new_nc: int = (st.cls_names as PackedStringArray).size()
	if new_nc > int(st.n_cls):
		var old_nc: int = int(st.n_cls)
		st.n_cls = new_nc
		var mask: PackedByteArray = st.m_cls_mask
		var rc: PackedFloat64Array = st.reached_c
		var vc: PackedFloat64Array = st.val_c
		if mask.size() < new_nc:
			mask.resize(new_nc)
			rc.resize(new_nc)
			vc.resize(new_nc)
		var cnames: PackedStringArray = st.cls_names
		for ci_n in range(old_nc, new_nc):
			mask[ci_n] = 1 if m_classes.has(cnames[ci_n]) else 0
			rc[ci_n] = 0.0
			vc[ci_n] = 0.0
		st.m_cls_mask = mask
		st.reached_c = rc
		st.val_c = vc
	return gi


static func _inputs(
	gd: GameData,
	db: WorldDB,
	m: Dictionary,
	heads_all: Dictionary = {},
	wset_all: Dictionary = {},
	provs_all: Variant = null,
	out_reg_val_by_class: Variant = null,
	prov_econ_cache: Variant = null,
	in_cfg_opt: Variant = null
) -> Dictionary:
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
		by_province = (
			db.count(Provinces.TABLE) > 0 and bool(gd.file(Provinces.FILE).get("economy_reads_provinces", false))
		)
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
	var lv: Dictionary = db.get_record("sects", str(m.sect_id)).get("levels", {})
	var heads_by_region: Dictionary = heads_all if not heads_all.is_empty() else _heads(db, gd)
	var wset_by_region: Dictionary = wset_all if not wset_all.is_empty() else _settlement_weight(gd, db)
	var reached := {}
	var reached_g := {}
	var need := {}
	var regions := {}
	for k in kinds:
		need[k] = 0.0
	var provs_of: Dictionary = (
		provs_all as Dictionary if provs_all is Dictionary else (_provinces_by_region(db) if by_province else {})
	)
	var tr_lv: float = float(lv.get("trade", 0))
	var mil_lv: float = float(lv.get("military", 0))
	var gp_cache: Dictionary = _FastHelpers.gp_cache_from_opt(gd, db, in_cfg_opt)
	var has_gp_we: bool = not bool(gp_cache.get("empty", true))
	var gp_reg_mil: Dictionary = gp_cache["reg_mil"] as Dictionary
	if has_gp_we:
		tr_lv += _FastHelpers.gp_market_trade_equiv(gp_cache, m)
	var inv_dr_tm: float = -1.0 / (float(acc_cfg.d_reach) * (1.0 + float(acc_cfg.trade_mult_per_level) * tr_lv))
	var lam_road_base: float = float(acc_cfg.lambda_road)
	var road_d_base: float = float(acc_cfg.road_danger)
	var lam_road_dmg: float = lam_road_base * pow(road_d_base, mil_lv)
	var lam_war: float = float(acc_cfg.lambda_war)
	var m_fill: Array = m.fill
	var n_f: int = m_fill.size()
	var n_kinds: int = kinds.size()
	var m_cls_mask: PackedByteArray = _in_cls_mask
	_in_cls_mask = PackedByteArray()
	var reached_c: PackedFloat64Array = _in_reached_c
	_in_reached_c = PackedFloat64Array()
	var val_c: PackedFloat64Array = _in_val_c
	_in_val_c = PackedFloat64Array()
	var rg_flat: PackedFloat64Array = _in_rg_flat
	_in_rg_flat = PackedFloat64Array()
	var fill_k: PackedFloat64Array = _in_fill_k
	_in_fill_k = PackedFloat64Array()
	if fill_k.size() < n_kinds * n_b:
		fill_k.resize(n_kinds * n_b)
	for ki in n_kinds:
		var fl_k: float = _in_k_floors[ki]
		var base_ki: int = ki * n_b
		for rl in n_b:
			fill_k[base_ki + rl] = float(basket[rl]) * maxf(float(m_fill[rl]) if rl < n_f else 1.0, fl_k)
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
	for cid in m.classes:
		reached[cid] = 0.0
		reached_g[cid] = {}
		var ci_m: Variant = cls_to_idx.get(cid)
		if ci_m != null:
			m_cls_mask[int(ci_m)] = 1
	if rg_flat.size() < n_goods:
		rg_flat.resize(n_goods)
	rg_flat.fill(0.0)
	var use_pec: bool = (
		by_province
		and prov_econ_cache is Dictionary
		and not (prov_econ_cache as Dictionary).is_empty()
		and int((prov_econ_cache as Dictionary).get("n_goods", -1)) == n_goods
		and int((prov_econ_cache as Dictionary).get("n_cls", -1)) == n_cls
	)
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
	var reg_st := {
		"gi_to_good": gi_to_good,
		"gi_to_ci": gi_to_ci,
		"cls_names": cls_names,
		"n_goods": n_goods,
		"n_cls": n_cls,
		"rg_flat": rg_flat,
		"m_cls_mask": m_cls_mask,
		"reached_c": reached_c,
		"val_c": val_c
	}
	for rid in m.regions:
		var r: Dictionary = db.get_record("regions", rid)
		reg_recs[rid] = r
		var reach: float = exp(float(m.regions[rid].d) * inv_dr_tm)
		var lrd_r: float = lam_road_dmg
		if has_gp_we and not gp_reg_mil.is_empty():
			var gp_mil_r: float = float(gp_reg_mil.get(str(rid), 0.0))
			if gp_mil_r > 0.0:
				lrd_r = lam_road_base * pow(road_d_base, mil_lv + gp_mil_r)
		var safe: float = clampf(
			1.0 - lrd_r * (1.0 - reach) - (lam_war if bool(r.get("war", false)) else 0.0), 0.0, 1.0
		)
		var acc: float = reach * safe
		if use_pec:
			var ridx_v: Variant = pec_rid_to_ridx.get(rid)
			if ridx_v != null:
				var ridx: int = int(ridx_v)
				var wsum: float = pec_wsum[ridx]
				acc = (pec_asum[ridx] * safe) / wsum if wsum > 0.0 else safe
				var rg_base: int = ridx * n_goods
				var has_nz: bool = ridx < pec_nz_goods.size()
				var nz_iter: Array = pec_nz_goods[ridx] as Array if has_nz else []
				var count_it: int = nz_iter.size() if has_nz else n_goods
				for idx_it in count_it:
					var gi: int = int(nz_iter[idx_it]) if has_nz else idx_it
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
						reg_st.rg_flat = rg_flat
						reg_st.m_cls_mask = m_cls_mask
						reg_st.reached_c = reached_c
						reg_st.val_c = val_c
						gi = _register_input_good(gd, gm_bundle, str(g), m.classes, reg_st)
						gi_to_good = reg_st.gi_to_good
						gi_to_ci = reg_st.gi_to_ci
						cls_names = reg_st.cls_names
						n_goods = int(reg_st.n_goods)
						n_cls = int(reg_st.n_cls)
						rg_flat = reg_st.rg_flat
						m_cls_mask = reg_st.m_cls_mask
						reached_c = reg_st.reached_c
						val_c = reg_st.val_c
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
					reg_st.rg_flat = rg_flat
					reg_st.m_cls_mask = m_cls_mask
					reg_st.reached_c = reached_c
					reg_st.val_c = val_c
					gi = _register_input_good(gd, gm_bundle, str(g), m.classes, reg_st)
					gi_to_good = reg_st.gi_to_good
					gi_to_ci = reg_st.gi_to_ci
					cls_names = reg_st.cls_names
					n_goods = int(reg_st.n_goods)
					n_cls = int(reg_st.n_cls)
					rg_flat = reg_st.rg_flat
					m_cls_mask = reg_st.m_cls_mask
					reached_c = reg_st.reached_c
					val_c = reg_st.val_c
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
		r["d_loc"] = nd
	for ci in n_cls:
		if m_cls_mask[ci] == 1:
			reached[cls_names[ci]] = reached_c[ci]
	for gi in n_goods:
		var rgv: float = rg_flat[gi]
		if rgv != 0.0:
			(reached_g[cls_names[gi_to_ci[gi]]] as Dictionary)[gi_to_good[gi]] = rgv
	_in_cls_mask = m_cls_mask
	_in_reached_c = reached_c
	_in_val_c = val_c
	_in_rg_flat = rg_flat
	_in_fill_k = fill_k
	return {
		"collect": _collect(cfg, int(lv.get("holdings", 0))),
		"reached": reached,
		"reached_g": reached_g,
		"need": need,
		"regions": regions,
		"reg_recs": reg_recs
	}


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


static func _collect(cfg: Dictionary, holdings: int) -> float:
	return float(cfg.supply.s_max) * (holdings + 1) / (holdings + 1 + float(cfg.supply.get("h_half", 6)))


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
		_inc_head(out, rid, mini(rl_raw, max_rl) if has_gd_realms else rl_raw, r_cnt)
	return out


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
			if w.has(pk) and not bool(p.get("hidden", false)):
				rows.append([p, str(p.get("region_id", "")), float(w[pk])])
		_wset_places_cache[db_id] = [n_pl, rows]
	var out := {}
	for row in rows:
		var loc_v: Variant = (row[0] as Dictionary).get("local")
		var rid: String = row[1]
		out[rid] = (
			float(out.get(rid, 0.0)) + (float((loc_v as Dictionary).pop) if loc_v is Dictionary else float(row[2]))
		)
	_wset_cache[db_id] = [n_pl, out]
	return out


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
	var reached := {}
	for mid in ins:
		var rg := {}
		for cid in ins[mid].reached_g:
			for g in ins[mid].reached_g[cid]:
				rg[g] = float(ins[mid].reached_g[cid][g])
		reached[mid] = rg
	var craft_draw: Dictionary = CraftEconomy.build(
		gd, db, CraftEconomy.heads_by_market(db, heads_all, [], gd.realms().size()), reached
	)
	var sect_k := {}
	for m in markets:
		var sd := _sect_raw_demand(gd, db, m)
		for k in kinds:
			sect_k[k] = float(sect_k.get(k, 0.0)) + float(sd.get(k, 0.0)) + float(sd.get("__works_" + k, 0.0))
	var craft_kind := {}
	var craft_cls := {}
	for mid in craft_draw:
		for g in craft_draw[mid]:
			var gk: String = kind_of(gd, str(g))
			var gc: String = class_of(gd, str(g))
			craft_kind[gk] = float(craft_kind.get(gk, 0.0)) + float(craft_draw[mid][g])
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
		dscale[k] = (
			1.0
			if float(n_tot[k]) <= 0.0
			else (
				maxf(0.0, float(s_tot[k]) / target - float(craft_kind.get(k, 0.0)) - float(sect_k.get(k, 0.0)))
				/ float(n_tot[k])
			)
		)
	var bs := {}
	for cid in s_cls:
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
			var d: float = (
				c.bs * EconomyRules.demand(cfg, k, float(dscale[k]), float(x.need[k]))
				+ _sect_class_demand(cfg, m.classes, cid, k, float(c.bs), sd_m)
				+ float(craft_cls.get(str(m.id), {}).get(cid, 0.0))
			)
			c.d_min = maxf(1.0, float(cfg.demand.d_min_share) * d)
			c.stock = maxf(0.0, float(cfg.classes.c_ref[k]) * d - s)
			if c.stock <= 0.0:
				c.stock = (1.0 - float(cfg.classes.dk[k])) * maxf(0.0, s - d)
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
		for rid in x.regions:
			var d_own := {}
			for cid in m.classes:
				var k: String = kind_of_class(cid)
				d_own[cid] = (
					float(bs.get(cid, 0.0))
					* float(dscale[k])
					* float(cfg.classes.bmix.get(k, 0.0))
					* float(x.regions[rid].need[k])
				)
			m.regions[rid]["d_r"] = d_own
	db.put(TABLE, {"id": "mk_calibration", "d_scale": dscale, "bs": bs})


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
	var by_province: bool = (
		db.count(Provinces.TABLE) > 0 and bool(gd.file(Provinces.FILE).get("economy_reads_provinces", false))
	)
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
	var kinds_hoist: Array = cls_cfg.order
	if _in_k_floors.size() < kinds_hoist.size():
		_in_k_floors.resize(kinds_hoist.size())
	for ki_h in kinds_hoist.size():
		_in_k_floors[ki_h] = float(cls_cfg.sub_floor.get(kinds_hoist[ki_h], 0.0))
	var basket_hoist: Array = cfg.demand.basket
	var gp_cache_s: Dictionary = _FastHelpers.gp_econ_cache(gd, db)
	var in_cfg_hoist := {
		"cfg": cfg,
		"kinds": kinds_hoist,
		"by_province": by_province,
		"acc_cfg": cfg.access,
		"basket": basket_hoist,
		"set_w": float(cfg.demand.set_w),
		"n_b": basket_hoist.size(),
		"gm_bundle": Provinces._good_meta_map(gd),
		"gp_cache": gp_cache_s
	}
	for m in markets:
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
		for cid in m.classes:
			var c: Dictionary = m.classes[cid]
			var k_v: Variant = c.get("kind", null)
			var k: String = k_v as String if k_v is String else kind_of_class(cid)
			c["tariff_in"] = 0.0
			var s: float = hf * float(x.reached[cid])
			var d_pre: float = (
				float(c.bs) * maxf(0.0, float(c.d_scale) * float(bmix_map.get(k, 0.0)) * float(x.need[k]))
				+ _sect_class_demand(cfg, m.classes, cid, k, float(c.bs), sd_m)
			)
			var p_eff: float = (
				clampf(
					float(pl_buy.get(cid, 0.0)) - float(pl_sell.get(cid, 0.0)),
					-player_cap_f * d_pre,
					player_cap_f * d_pre
				)
				if has_pl
				else 0.0
			)
			var own: Dictionary = x.reached_g[cid]
			for g in own:
				own[g] = hf * float(own[g])
			var sold: Dictionary = pl_sold_g.get(cid, empty_ro) if has_pl else empty_ro
			var bought: Dictionary = (pl_bought_g.get(cid, {}) as Dictionary).duplicate() if has_pl else {}
			var c_pool: Dictionary = c.pool
			var x_pre := {}
			var sh_tot: float = 0.0
			var s_sh: float = 0.0
			var sh_n: int = 0
			var x_tot: float = 0.0
			var has_sold: bool = has_pl and not sold.is_empty()
			var has_bought: bool = has_pl and not bought.is_empty()
			if not has_sold and not has_bought:
				if _sh_keys.size() < c_pool.size():
					_sh_keys.resize(c_pool.size())
					_sh_xp.resize(c_pool.size())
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
				for d_s in [c_pool, own, sold, bought]:
					for g in d_s:
						seen_g[g] = true
				if _sh_keys.size() < seen_g.size():
					_sh_keys.resize(seen_g.size())
					_sh_xp.resize(seen_g.size())
				for g in seen_g:
					var pv: float = float(c_pool.get(g, 0.0))
					var ov: float = float(own.get(g, 0.0))
					var vg: float = pv + ov + (float(sold.get(g, 0.0)) if has_sold else 0.0)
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
			row[cid] = {
				"s": s,
				"s_sh": s_sh,
				"d": d_final,
				"imp": 0.0,
				"exp": 0.0,
				"own": own,
				"sold": sold,
				"bought": bought,
				"x_pre": x_pre,
				"x_tot": x_tot,
				"ex": ex,
				"avail": maxf(0.0, sh_tot - d_final),
				"imp_g": {}
			}
		pre[mid] = row
	store_rvc_outer(shared_idx, reg_val_by_class)
	CraftEconomy.draw_inputs(gd, db, pre, markets, ins)
	for mid in pre:
		for cid in pre[mid]:
			var r_c: Dictionary = pre[mid][cid]
			r_c["avail"] = maxf(0.0, float(r_c.avail) - float(r_c.get("craft_in", 0.0)))
	if bool(cfg.links.get("enabled", true)):
		_flows(gd, db, money, pre, idx_d.get("nonplayer_heads_by_region", heads_all) as Dictionary, gp_cache_s)
	else:
		for l_off in db.get_record(TABLE, "mk_links").get("links", []):
			if l_off is Dictionary:
				(l_off as Dictionary)["flow_ab"] = 0.0
				(l_off as Dictionary)["flow_ba"] = 0.0
	if _season_native_tail(gd, db, cfg, markets, ins, pre, heads_all, mil_by_great):
		return
	var db_id_ck: int = db.get_instance_id()
	if not (_compose_keys_cache.get(db_id_ck) is Dictionary):
		if _compose_keys_cache.size() >= 8:
			_compose_keys_cache.clear()
		_compose_keys_cache[db_id_ck] = {}
	var ck_db: Dictionary = _compose_keys_cache[db_id_ck] as Dictionary
	for m in markets:
		var mid: String = str(m.id)
		var x: Dictionary = ins[mid]
		var x_regs: Dictionary = x.regions
		var p_m: Dictionary = pre[mid]
		if not (ck_db.get(mid) is Dictionary):
			ck_db[mid] = {}
		var ck_m: Dictionary = ck_db[mid] as Dictionary
		var tot_value := {}
		var tot_d := {}
		for cid in m.classes:
			var c: Dictionary = m.classes[cid]
			var k_v: Variant = c.get("kind", null)
			var k: String = k_v as String if k_v is String else kind_of_class(cid)
			var r: Dictionary = p_m[cid]
			var r_imp: float = float(r.imp)
			var r_exp: float = float(r.exp)
			var d: float = float(r.d)
			var c_dmin: float = float(c.d_min)
			var c_p_old: float = float(c.p)
			var p_hi: float = float(p_maxeff_map[k] if float(c.cover) < c_short_f else p_max_map[k])
			var cover_new: float = (float(c.stock_sh) + float(r.s_sh) + r_imp - r_exp) / maxf(d, c_dmin)
			var p_star: float = (
				p_hi
				if cover_new <= 0.0
				else clampf(pow(cover_new / float(c_ref_map[k]), -float(eps_map[k])), float(p_min_map[k]), p_hi)
			)
			var dl_k: float = float(delta_map[k])
			var total: float = r_imp + float(r.x_tot)
			var left: float = maxf(0.0, total - r_exp - d)
			var spoil: float = float(dk_map[k]) * left
			var over: float = maxf(0.0, (left - spoil) - float(scap_map[k]) * maxf(d, c_dmin))
			if not (ck_m.get(cid) is Array):
				ck_m[cid] = []
			var comp := TradeGoods.compose(
				cfg,
				c.pool,
				r.own,
				r.imp_g,
				r.sold,
				r.bought,
				r_exp + maxf(0.0, d - float(r.get("craft_in", 0.0))) + spoil + over,
				r_exp,
				uval_map,
				false,
				ck_m[cid] as Array
			)
			c.pool = comp.pool
			c.stock_sh = float(comp.shelved)
			c.short = maxf(0.0, d - (total - r_exp))
			c.p = snappedf(clampf(c_p_old * pow(p_star / c_p_old, p_alpha), c_p_old / dl_k, c_p_old * dl_k), 0.000001)
			c.cover = cover_new
			c.s = float(r.s) + r_imp - r_exp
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
	CraftEconomy.settle(
		gd, db, CraftEconomy.heads_by_market(db, heads_all, markets, gd.realms().size()), markets, mil_by_great
	)
	_write_crafted_price_indices(db, markets, ins)
	for m in markets:
		m["player_last"] = m.get("player", {})
		m["player"] = {}
		m.season = int(m.season) + 1
	_world_shares(db, markets)
	_quantize_market_prices(db, markets, float(cfg.local.loc_band))
	_sync_sect_price_indices(db)
	_track_chronic_shortages(gd, db, cfg, markets)
	_decay_black_market_heat(gd, db)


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
	var cls_cfg: Dictionary = gd.file(FILE).classes
	var kind_list := PackedStringArray()
	var kind_to_ki: Dictionary = {}
	for k in cls_cfg.order:
		kind_to_ki[str(k)] = kind_list.size()
		kind_list.append(str(k))
	var cids: Array = class_ids(gd)
	if kind_list.is_empty() or cids.is_empty():
		return {}
	var cls_list := PackedStringArray()
	var cls_to_ci: Dictionary = {}
	var cls_kind := PackedInt32Array()
	var kind_has_classes := PackedByteArray()
	kind_has_classes.resize(kind_list.size())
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
	var cand_seen: Dictionary = {}
	for gs_v in Provinces._good_meta_map(gd).gi_to_good:
		cand_seen[str(gs_v)] = true
	for gs_v in CraftEconomy._recipe_meta(gd).all_goods:
		cand_seen[str(gs_v)] = true
	var cand_sorted: Array = cand_seen.keys()
	cand_sorted.sort()
	var uval_map: Dictionary = TradeGoods.unit_value_map(gd)
	var good_list := PackedStringArray()
	var good_to_gi: Dictionary = {}
	var good_cls := PackedInt32Array()
	var good_uval := PackedFloat64Array()
	var cls_goods_lists: Array = []
	for _ci in cls_list.size():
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
		"craft_meta": CraftEconomy.native_settle_meta(gd, good_to_gi)
	}
	_prune_gd_cache(_native_econ_meta_cache, 16)
	_native_econ_meta_cache[gid] = built
	return built


static func _pack_kind_cfg(names: PackedStringArray, tbl: Dictionary, default_zero: bool = false) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(names.size())
	for i in names.size():
		out[i] = float(tbl.get(names[i], 0.0)) if default_zero else float(tbl[names[i]])
	return out


static func _pack_good_map(
	src: Dictionary,
	dst: PackedFloat64Array,
	mg_base: int,
	good_to_gi: Dictionary,
	good_cls: PackedInt32Array,
	ci: int,
	reject_neg: bool = false
) -> bool:
	for g in src:
		var gi_v: Variant = good_to_gi.get(g)
		if gi_v == null or good_cls[int(gi_v)] != ci:
			return false
		var v: float = float(src[g])
		if reject_neg and v < 0.0:
			return false
		dst[mg_base + int(gi_v)] = v
	return true


static func _season_native_tail(
	gd: GameData,
	db: WorldDB,
	cfg: Dictionary,
	markets: Array,
	ins: Dictionary,
	pre: Dictionary,
	heads_all: Dictionary,
	mil_by_great: Dictionary
) -> bool:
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

	var cc_list: Array = craft_meta.get("cc_list", [])
	var n_cc: int = int(craft_meta.get("n_craft_classes", 0))
	var ck_names: PackedStringArray = craft_meta.get("ck_names", PackedStringArray())
	var cc_kind: PackedInt32Array = craft_meta.get("cc_kind", PackedInt32Array())
	var n_regions: int = 0
	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var mid: String = str(m.id)
		var m_cls: Dictionary = m.classes
		if m_cls.size() != n_cls or not (pre.get(mid) is Dictionary) or not (ins.get(mid) is Dictionary):
			return false
		var pm: Dictionary = pre[mid] as Dictionary
		for ci in n_cls:
			var cid: String = cls_list[ci]
			var mc_v: Variant = m_cls.get(cid, null)
			if not (mc_v is Dictionary) or not pm.has(cid):
				return false
			var mk_v: Variant = (mc_v as Dictionary).get("kind", null)
			if (mk_v as String if mk_v is String else kind_of_class(cid)) != kind_list[cls_kind[ci]]:
				return false
		n_regions += ((ins[mid] as Dictionary).regions as Dictionary).size()

	var basket_arr: Array = cfg.demand.basket
	var tp_arr: Array = cfg.crafted.tp_by_realm
	var n_realms: int = basket_arr.size()
	var m_has_crafted: PackedByteArray = _EconFast.prepare_craft_flags(
		markets, cc_list, cc_kind, ck_names, n_realms, tp_arr.size(), gd.realms().size()
	)
	var any_has_crafted: bool = not m_has_crafted.is_empty()

	var mc_sz: int = n_markets * n_cls
	var mg_sz: int = n_markets * n_goods
	if _ne_mc_p_old.size() < mc_sz:
		for a in [
			_ne_mc_p_old,
			_ne_mc_cover_old,
			_ne_mc_stock_sh_old,
			_ne_mc_d_min,
			_ne_mc_bs,
			_ne_mc_d_scale,
			_ne_mc_s_pre,
			_ne_mc_s_sh,
			_ne_mc_d,
			_ne_mc_craft_in,
			_ne_mc_imp,
			_ne_mc_exp,
			_ne_mc_x_tot
		]:
			a.resize(mc_sz)
	if _ne_mg_pool_old.size() < mg_sz:
		_ne_mg_pool_old.resize(mg_sz)
		_ne_mg_own.resize(mg_sz)
		_ne_mg_imp_g.resize(mg_sz)
		_ne_mg_bought.resize(mg_sz)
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
			if not _pack_good_map(c.pool, _ne_mg_pool_old, mg_base, good_to_gi, good_cls, ci):
				return false
			if not _pack_good_map(pr.own, _ne_mg_own, mg_base, good_to_gi, good_cls, ci):
				return false
			if (
				not (pr.imp_g as Dictionary).is_empty()
				and not _pack_good_map(pr.imp_g, _ne_mg_imp_g, mg_base, good_to_gi, good_cls, ci)
			):
				return false
			if not (pr.sold as Dictionary).is_empty():
				if not any_sold:
					mg_sold.resize(mg_sz)
					mg_sold.fill(0.0)
					any_sold = true
				if not _pack_good_map(pr.sold, mg_sold, mg_base, good_to_gi, good_cls, ci):
					return false
			if not (pr.bought as Dictionary).is_empty():
				any_bought = true
				if not _pack_good_map(pr.bought, _ne_mg_bought, mg_base, good_to_gi, good_cls, ci, true):
					return false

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
			reg_rm_list[ri_cur] = rm
			reg_rec_list[ri_cur] = r_v as Dictionary if r_v != null else db.get_record("regions", str(rid))
			_ne_reg_market[ri_cur] = mi
			_ne_reg_acc[ri_cur] = float(rx.acc)
			var rc_base: int = ri_cur * n_cls
			var rk_base: int = ri_cur * n_kinds
			for ci in n_cls:
				_ne_reg_val_rc[rc_base + ci] = float(rx.value[cls_list[ci]])
			for ki in n_kinds:
				_ne_reg_need_rk[rk_base + ki] = float(rx.need[kind_list[ki]])
			var tr_v: Variant = rm.get("trades")
			if tr_v is Dictionary and not (tr_v as Dictionary).is_empty():
				_ne_reg_has_trades[ri_cur] = 1
				if not any_reg_trades:
					reg_trade_buy.resize(rc_sz)
					reg_trade_buy.fill(0.0)
					reg_trade_sell.resize(rc_sz)
					reg_trade_sell.fill(0.0)
					any_reg_trades = true
				for ci in n_cls:
					var tv_d: Variant = (tr_v as Dictionary).get(cls_list[ci])
					if tv_d is Dictionary and not (tv_d as Dictionary).is_empty():
						reg_trade_buy[rc_base + ci] = float((tv_d as Dictionary).get("buy", 0.0))
						reg_trade_sell[rc_base + ci] = float((tv_d as Dictionary).get("sell", 0.0))
			else:
				_ne_reg_has_trades[ri_cur] = 0
			ri_cur += 1

	var params := {
		"n_markets": n_markets,
		"n_regions": n_regions,
		"n_classes": n_cls,
		"n_kinds": n_kinds,
		"n_goods": n_goods,
		"cls_kind": cls_kind,
		"good_cls": good_cls,
		"good_uval": good_uval,
		"reg_market": _ne_reg_market,
		"k_dk": _pack_kind_cfg(kind_list, cls_cfg.dk),
		"k_s_cap": _pack_kind_cfg(kind_list, cls_cfg.s_cap),
		"k_bmix": _pack_kind_cfg(kind_list, cls_cfg.bmix, true),
		"k_p_max": _pack_kind_cfg(kind_list, cls_cfg.p_max),
		"k_p_maxeff": _pack_kind_cfg(kind_list, cls_cfg.p_maxeff),
		"k_p_min": _pack_kind_cfg(kind_list, cls_cfg.p_min),
		"k_c_ref": _pack_kind_cfg(kind_list, cls_cfg.c_ref),
		"k_eps": _pack_kind_cfg(kind_list, cls_cfg.eps),
		"k_delta": _pack_kind_cfg(kind_list, cls_cfg.delta),
		"c_short": float(cfg.price.c_short),
		"p_alpha": float(cfg.price.alpha),
		"dust": float(cfg.goods.dust),
		"pl_mem": float(cfg.local.pl_mem),
		"loc_band": float(cfg.local.loc_band),
		"mc_p_old": _ne_mc_p_old,
		"mc_cover_old": _ne_mc_cover_old,
		"mc_stock_sh_old": _ne_mc_stock_sh_old,
		"mc_d_min": _ne_mc_d_min,
		"mc_bs": _ne_mc_bs,
		"mc_d_scale": _ne_mc_d_scale,
		"mc_s_pre": _ne_mc_s_pre,
		"mc_s_sh": _ne_mc_s_sh,
		"mc_d": _ne_mc_d,
		"mc_craft_in": _ne_mc_craft_in,
		"mc_imp": _ne_mc_imp,
		"mc_exp": _ne_mc_exp,
		"mc_x_tot": _ne_mc_x_tot,
		"mg_pool_old": _ne_mg_pool_old,
		"mg_own": _ne_mg_own,
		"mg_imp_g": _ne_mg_imp_g,
		"reg_acc": _ne_reg_acc,
		"reg_val_rc": _ne_reg_val_rc,
		"reg_need_rk": _ne_reg_need_rk,
		"reg_has_trades": _ne_reg_has_trades,
	}
	if any_sold:
		params["mg_sold"] = mg_sold
	if any_bought:
		params["mg_bought"] = _ne_mg_bought
	if any_reg_trades:
		params["reg_trade_buy"] = reg_trade_buy
		params["reg_trade_sell"] = reg_trade_sell

	var n_ck: int = ck_names.size()
	var ck_has_classes: PackedByteArray = craft_meta.get("ck_has_classes", PackedByteArray())
	var has_cr_flows: bool = false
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
					_ne_prev_wsh[int(gi_v)] = float((wsh_rc as Dictionary)[g])
					_ne_prev_wsh_pres[int(gi_v)] = 1
		var basket_p := PackedFloat64Array()
		basket_p.resize(n_realms)
		var tp_p := PackedInt32Array()
		tp_p.resize(n_realms)
		for rl in n_realms:
			basket_p[rl] = float(basket_arr[rl])
			tp_p[rl] = int(tp_arr[rl])
		var heads_by_m: Dictionary = CraftEconomy.heads_by_market(db, heads_all, markets, n_realms)
		var mhr_sz: int = n_markets * n_realms
		var mcc_sz: int = n_markets * n_cc
		if _ne_m_heads.size() < mhr_sz:
			_ne_m_heads.resize(mhr_sz)
			_ne_m_fill.resize(mhr_sz)
		if _ne_m_mil_spend.size() < n_markets:
			_ne_m_mil_spend.resize(n_markets)
		if _ne_mcc_p_old.size() < mcc_sz:
			for a in [
				_ne_mcc_p_old,
				_ne_mcc_cover_old,
				_ne_mcc_stock_old,
				_ne_mcc_d_min,
				_ne_mcc_out,
				_ne_mcc_plan_old,
				_ne_mcc_plan_ref_old,
				_ne_mcc_fill_now
			]:
				a.resize(mcc_sz)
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
				mcc_pl_buy.resize(mcc_sz)
				mcc_pl_buy.fill(0.0)
				mcc_pl_sell.resize(mcc_sz)
				mcc_pl_sell.fill(0.0)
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
		(
			params
			. merge(
				{
					"n_craft_classes": n_cc,
					"n_craft_kinds": n_ck,
					"n_groups": int(craft_meta.n_groups),
					"n_realms": n_realms,
					"prev_world_shares": _ne_prev_wsh,
					"prev_wsh_present": _ne_prev_wsh_pres,
					"prev_wsh_cls_nonempty": _ne_prev_wsh_ne,
					"sc_sigma": float(cfg.goods.sigma),
					"sc_eta": float(cfg.goods.eta),
					"sc_wmin": float(cfg.goods.wsh_min),
					"grp_offsets": craft_meta.grp_offsets,
					"grp_gi": craft_meta.grp_gi,
					"grp_inv_n": craft_meta.grp_inv_n,
					"cc_kind": cc_kind,
					"cc_tier": craft_meta.cc_tier,
					"cc_realm": craft_meta.cc_realm,
					"cc_rec_offsets": craft_meta.cc_rec_offsets,
					"rec_is_named": craft_meta.rec_is_named,
					"rec_share": craft_meta.rec_share,
					"rec_grp_idx": craft_meta.rec_grp_idx,
					"rec_ing_offsets": craft_meta.rec_ing_offsets,
					"rec_ing_gi": craft_meta.rec_ing_gi,
					"rec_ing_a": craft_meta.rec_ing_a,
					"ck_p_max": _pack_kind_cfg(ck_names, cls_cfg.p_max),
					"ck_p_maxeff": _pack_kind_cfg(ck_names, cls_cfg.p_maxeff),
					"ck_p_min": _pack_kind_cfg(ck_names, cls_cfg.p_min),
					"ck_c_ref": _pack_kind_cfg(ck_names, cls_cfg.c_ref),
					"ck_eps": _pack_kind_cfg(ck_names, cls_cfg.eps),
					"ck_delta": _pack_kind_cfg(ck_names, cls_cfg.delta),
					"ck_dk": _pack_kind_cfg(ck_names, cls_cfg.dk),
					"ck_s_cap": _pack_kind_cfg(ck_names, cls_cfg.s_cap),
					"ck_mil_mix": _pack_kind_cfg(ck_names, cfg.demand.mix.military, true),
					"basket": basket_p,
					"tp_by_realm": tp_p,
					"bmix_pill": float(cls_cfg.bmix.get("pill", 0.0)),
					"goods_frac": float(cfg.demand.goods_frac),
					"player_cap": float(cfg.shop.player_cap),
					"cr_kappa": float(cfg.crafted.kappa),
					"cr_lambda": float(cfg.crafted.lambda),
					"cr_clo": float(cfg.crafted.c_lo),
					"cr_phip": float(cfg.crafted.phi_p),
					"cr_alphap": float(cfg.crafted.alpha_p),
					"cr_deltap": float(cfg.crafted.delta_p),
					"cr_fill_tol": float(cfg.crafted.fill_tol),
					"cr_rho_ref": float(cfg.crafted.get("rho_ref", 0.0)),
					"cr_shortage_plan_step_min": float(cfg.crafted.get("shortage_plan_step_min", 0.15)),
					"m_heads": _ne_m_heads,
					"m_fill": _ne_m_fill,
					"m_mil_spend": _ne_m_mil_spend,
					"m_has_crafted": m_has_crafted,
					"mcc_p_old": _ne_mcc_p_old,
					"mcc_cover_old": _ne_mcc_cover_old,
					"mcc_stock_old": _ne_mcc_stock_old,
					"mcc_d_min": _ne_mcc_d_min,
					"mcc_out": _ne_mcc_out,
					"mcc_plan_old": _ne_mcc_plan_old,
					"mcc_plan_ref_old": _ne_mcc_plan_ref_old,
					"mcc_fill_now": _ne_mcc_fill_now,
				},
				true
			)
		)
		if any_pl_cr:
			params["mcc_pl_buy"] = mcc_pl_buy
			params["mcc_pl_sell"] = mcc_pl_sell
		has_cr_flows = _EconFast.pack_crafted_flows(markets, m_has_crafted, cc_list, mcc_sz, params)

	var res: Dictionary = _WorldSimBackend.step_economy_markets(params)
	if res.is_empty():
		return false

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
			_EconFast.writeback_crafted_market(
				m.crafted, cc_list, mi * n_cc, mcc_p_new, mcc_cover_new, mcc_s_new, mcc_d_new,
				mcc_stock_new, mcc_plan_new, mcc_plan_ref_new, mcc_fill_new, has_cr_flows
			)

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
			var mck_base: int = mi * n_ck
			for cci in n_cc:
				p_loc[cc_list[cci]] = mcc_p_new[mcc_base + cci]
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
	if not any_has_crafted:
		CraftEconomy.settle(
			gd, db, CraftEconomy.heads_by_market(db, heads_all, markets, gd.realms().size()), markets, mil_by_great
		)
		_write_crafted_price_indices(db, markets, ins)
	db.put(TABLE, wsh_out)
	for m in markets:
		m["player_last"] = m.get("player", {})
		m["player"] = {}
		m.season = int(m.season) + 1
	_quantize_market_prices(db, markets, float(cfg.local.loc_band))
	_sync_sect_price_indices(db)
	_track_chronic_shortages(gd, db, cfg, markets)
	_decay_black_market_heat(gd, db)
	return true


static func _write_crafted_price_indices(db: WorldDB, markets: Array, ins: Dictionary) -> void:
	for m in markets:
		var crafted_pi := {}
		var kw_num := {}
		var kw_den := {}
		for cid in m.get("crafted", {}):
			var cc: Dictionary = m.crafted[cid]
			var cp: float = float(cc.p)
			crafted_pi[cid] = cp
			var kk: String = str(cc.kind)
			var cd_w: float = maxf(float(cc.d), 1e-6)
			kw_num[kk] = float(kw_num.get(kk, 0.0)) + cd_w * cp
			kw_den[kk] = float(kw_den.get(kk, 0.0)) + cd_w
		for kk in kw_num:
			crafted_pi[kk] = snappedf(float(kw_num[kk]) / maxf(float(kw_den[kk]), 1e-12), 0.000001)
		var x_reg_recs: Dictionary = (ins[str(m.id)] as Dictionary).get("reg_recs", {}) if ins.has(str(m.id)) else {}
		for rid in m.regions:
			var r: Dictionary = x_reg_recs[rid] as Dictionary if x_reg_recs.has(rid) else db.get_record("regions", rid)
			var pi: Dictionary = r.get("price_index", {})
			for ck in crafted_pi:
				pi[ck] = crafted_pi[ck]
			r["price_index"] = pi


static func _sync_sect_price_indices(db: WorldDB) -> void:
	if db == null:
		return
	for s_v in db.all("sects"):
		if not (s_v is Dictionary):
			continue
		var s: Dictionary = s_v as Dictionary
		if str(s.get("status", "")) != "active":
			continue
		var rid: String = ""
		var hq_pid: String = str(s.get("hq_place_id", ""))
		if hq_pid != "":
			rid = str(db.peek_record("places", hq_pid).get("region_id", ""))
		if rid == "":
			var regs: Array = Array(s.get("regions", []))
			if not regs.is_empty():
				rid = str(regs[0])
		if rid == "":
			continue
		var pi_v: Variant = db.peek_record("regions", rid).get("price_index", null)
		if pi_v is Dictionary and not (pi_v as Dictionary).is_empty():
			s["local_price_index"] = (pi_v as Dictionary).duplicate()


## Tracks per-market chronic ceiling streaks (`P >= P_max * 0.98` for `shortage_streak_seasons` consecutive seasons)
## and logs a `shortage` WorldDB event (with per-class cooldown) so quest shortage templates trigger cleanly.
static func _shortage_class_label(cid: String, kind: String) -> String:
	var kind_labels := {
		"herb": "Spirit Herbs",
		"ore": "Spirit Ores",
		"beast": "Beast Materials",
		"special": "Rare Curios",
		"pill": "Pills",
		"talisman": "Talismans",
		"artifact": "Artifacts",
	}
	var base_lbl: String = str(kind_labels.get(kind, kind.capitalize()))
	var suffix: String = cid.trim_prefix(kind)
	if suffix.is_valid_int():
		return "Tier %d %s" % [int(suffix), base_lbl]
	return base_lbl


static func _decay_black_market_heat(gd: GameData, db: WorldDB) -> void:
	_FastHelpers.decay_black_market_heat_sparse(gd, db)


static func _track_chronic_shortages(gd: GameData, db: WorldDB, cfg: Dictionary, markets: Array) -> void:
	if db == null or markets.is_empty():
		return
	var price_cfg: Dictionary = cfg.get("price", {}) as Dictionary
	var streak_thr: int = maxi(1, int(price_cfg.get("shortage_streak_seasons", 4)))
	var cooldown_s: int = maxi(1, int(price_cfg.get("shortage_event_cooldown_seasons", 8)))
	var p_max_map: Dictionary = cfg.get("classes", {}).get("p_max", {}) as Dictionary
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
	var w_meta: Dictionary = db.peek_record("world", "w_meta")
	var has_wmeta: bool = not w_meta.is_empty() and w_meta.has("year")
	var w_year: int = int(w_meta.get("year", 1200)) if has_wmeta else 1200
	var w_season: int = int(w_meta.get("season", 0)) if has_wmeta else 0
	for m_v in markets:
		if not (m_v is Dictionary):
			continue
		var m: Dictionary = m_v as Dictionary
		var m_season: int = int(m.get("season", 0))
		var streaks: Dictionary = (
			m.get("shortage_streaks", {}) as Dictionary if m.get("shortage_streaks", null) is Dictionary else {}
		)
		var logged: Dictionary = (
			m.get("shortage_logged_season", {}) as Dictionary
			if m.get("shortage_logged_season", null) is Dictionary
			else {}
		)
		var active_shortages: Array = []
		var place_id: String = str(m.get("primary_market_place_id", m.get("hub_place_id", "")))
		var sid: String = str(m.get("sect_id", ""))
		var ev_year: int = w_year if has_wmeta else (1200 + int(m_season / spy))
		var ev_season: int = w_season if has_wmeta else posmod(m_season, spy)
		for bucket_v in [m.get("classes", {}), m.get("crafted", {})]:
			if not (bucket_v is Dictionary):
				continue
			var bucket: Dictionary = bucket_v as Dictionary
			for cid_v in bucket:
				var cid: String = str(cid_v)
				var c: Dictionary = bucket[cid_v] as Dictionary
				var kind_v: Variant = c.get("kind", null)
				var kind: String = kind_v as String if kind_v is String else kind_of_class(cid)
				var p_max_k: float = float(p_max_map.get(kind, 1.8))
				var p_val: float = float(c.get("p", 1.0))
				var d_val: float = float(c.get("d", 0.0))
				if d_val > 1e-6 and p_val >= p_max_k * 0.98 - 1e-6:
					var st_n: int = int(streaks.get(cid, 0)) + 1
					streaks[cid] = st_n
					if st_n >= streak_thr:
						active_shortages.append(cid)
						var last_s: int = int(logged.get(cid, -999999))
						if m_season - last_s >= cooldown_s:
							logged[cid] = m_season
							var place_name: String = (
								str(db.peek_record("places", place_id).get("name", place_id)) if place_id != "" else str(m.id)
							)
							var cls_label: String = _shortage_class_label(cid, kind)
							var cls_key: String = "ui.economy.class." + cid
							db.log_event(
								ev_year,
								ev_season,
								"shortage",
								"Chronic %s shortage grips %s (%.2fx price for %d seasons)."
								% [cls_label, place_name, p_val, st_n],
								[],
								[place_id] if place_id != "" else [],
								[],
								{
									"market_id": str(m.id),
									"sect_id": sid,
									"place_id": place_id,
									"class_id": cid,
									"class_key": cls_key,
									"kind": kind,
									"price": p_val,
									"streak": st_n,
									"text_key": "history.chronic_shortage",
									"text_params": {
										"class": cls_label,
										"class_key": cls_key,
										"class_id": cid,
										"place": place_name,
										"place_id": place_id,
										"price": "%.2f" % p_val,
										"streak": st_n,
									},
								}
							)
				else:
					streaks[cid] = 0
		m["shortage_streaks"] = streaks
		m["shortage_logged_season"] = logged
		m["active_shortages"] = active_shortages


static func _sect_class_demand(
	cfg: Dictionary, m_classes: Dictionary, cid: String, k: String, bs_val: float, sd_m: Dictionary
) -> float:
	var reg_d: float = bs_val * float(sd_m.get(k, 0.0))
	var w_tot: float = float(sd_m.get("__works_" + k, 0.0))
	if w_tot <= 0.0:
		return reg_d
	if k != "special":
		return reg_d + bs_val * w_tot
	var cap_s1: float = clampf(float(cfg.demand.get("wmix_special1_cap_share", 0.20)), 0.0, 1.0)
	var s1_bs: float = float((m_classes.get("special1", {}) as Dictionary).get("bs", bs_val if cid == "special1" else 0.5))
	var eff_s1: float = minf(s1_bs, cap_s1)
	if cid == "special1":
		return reg_d + eff_s1 * w_tot
	var other_bs_sum: float = 0.0
	for ocid in m_classes:
		var oc: Dictionary = m_classes[ocid] as Dictionary
		if str(oc.get("kind", kind_of_class(str(ocid)))) == "special" and str(ocid) != "special1":
			other_bs_sum += float(oc.get("bs", 0.0))
	var share_other: float = (bs_val / other_bs_sum) if other_bs_sum > 1e-9 else 1.0
	return reg_d + (1.0 - eff_s1) * share_other * w_tot


static func _accum_sect_demand(
	s: Dictionary, mix: Dictionary, wmix: Dictionary, gf: float, order_set: Dictionary, out: Dictionary, ms: float
) -> void:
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
			if order_set.has(k):
				var wk: String = "__works_" + str(k)
				out[wk] = float(out.get(wk, 0.0)) + gf * wd * float(wmix[k])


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
		if not by_great.has(target):
			by_great[target] = {}
		_accum_sect_demand(s, mix, wmix, gf, order_set, by_great[target] as Dictionary, ms)
	return by_great


static func _sect_raw_demand(gd: GameData, db: WorldDB, m: Dictionary) -> Dictionary:
	var cfg: Dictionary = gd.file(FILE)
	var mix: Dictionary = cfg.demand.mix
	var wmix: Dictionary = cfg.demand.wmix
	var gf: float = float(cfg.demand.goods_frac)
	var order_set := {}
	for k in cfg.classes.order:
		order_set[k] = true
	var out := {}
	for s in db.all("sects"):
		if (
			str(s.get("status", "")) != "active"
			or (str(s.id) != str(m.sect_id) and str(s.get("lord_id", "")) != str(m.sect_id))
		):
			continue
		_accum_sect_demand(s, mix, wmix, gf, order_set, out, SectEconomy.mil_spend_mean(s))
	return out


static func _sync_regions(db: WorldDB, gd: GameData = null) -> void:
	var db_id: int = db.get_instance_id()
	var n_tbl: int = db.count(TABLE)
	var sc_v: Variant = _sync_cache.get(db_id)
	if sc_v is Array and int((sc_v as Array)[0]) == n_tbl:
		var sc: Array = sc_v as Array
		var clean: bool = true
		for re in sc[1] as Array:
			var r_id_c: String = str(re[0])
			var r_cur: Dictionary = db.peek_record("regions", r_id_c)
			var cur_h: String = str(r_cur.get("holder", ""))
			if cur_h != str(re[1]):
				clean = false
				break
			var s_cur: Dictionary = db.peek_record("sects", cur_h) if cur_h != "" else {}
			var cur_g: bool = (
				not s_cur.is_empty()
				and str(s_cur.get("status", "")) == "active"
				and str(s_cur.get("kind", "")) == "great"
			)
			if cur_g != bool(re[2]):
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
	var dirty_primary := {}
	for r in db.all("regions"):
		var rid: String = str(r.id)
		var holder_s: String = str(r.get("holder", ""))
		var h_rec: Dictionary = db.peek_record("sects", holder_s) if holder_s != "" else {}
		var h_great: bool = (
			not h_rec.is_empty()
			and str(h_rec.get("kind", "")) == "great"
			and str(h_rec.get("status", "")) == "active"
		)
		reg_snaps.append([rid, holder_s, h_great])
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
				entry["d"] = Vector2(float(r.centre_tile[0]), float(r.centre_tile[1])).distance_to(
					Vector2(float(m.hub_tile[0]), float(m.hub_tile[1]))
				)
				entry["trades"] = {}
				m.regions[rid] = entry
				dirty_primary[want] = true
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
	_sync_cache[db_id] = [db.count(TABLE), reg_snaps]


## The links between markets (rule 12): two markets whose territories border, or whose seats both hold a teleport
## array, with both sects at Trade 1 or more, Openness above 0 and not at war with each other. Each link has its hub
## distance (built once, [method build]) and whether it runs through the arrays. Sorted by (id_A, id_B).
static func links(_gd: GameData, db: WorldDB) -> Array:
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


static func _openness(sect: Dictionary) -> int:
	return int(sect.get("dials", {}).get("openness", 2))


static func _flows(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	pre: Dictionary,
	heads_by_reg: Dictionary = {},
	gp_cache_opt: Variant = null
) -> void:
	var cfg: Dictionary = gd.file(FILE)
	var m_cfg: Dictionary = cfg.get("money", {}) as Dictionary
	var band_f: Array = m_cfg.get("pool_band", [3, 5]) as Array
	var mid_band_f: float = maxf(1.0, (float(band_f[0]) + float(band_f[1])) * 0.5)
	var reserve_mult_f: float = maxf(
		0.0, float(m_cfg.get("pool_reserve_seasons", WorldMoney._DEFAULT_POOL_RESERVE_SEASONS))
	)
	var flow_reserve_mult_f: float = (reserve_mult_f + 1.0) if reserve_mult_f > 0.0 else 0.0
	var m_base_f: float = float(m_cfg.get("mission_base", 10.0))
	var m_scale_f: Array = m_cfg.get("mission_scale", [1, 8, 60, 400, 3000]) as Array
	var m_scale_max: int = maxi(0, m_scale_f.size() - 1)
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
	var c_ref_map: Dictionary = cfg.classes.c_ref
	var pool_slots := {}
	var sect_slots := {}
	var flow_floors := {}
	var market_cache := {}
	var gp_cache: Dictionary = _FastHelpers.gp_cache_from_opt(gd, db, gp_cache_opt)
	var has_gp: bool = not bool(gp_cache.get("empty", true))
	var gp_link_cache := {}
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
		var op_i: int = _openness(s_r)
		if tr_i < 1 or op_i <= 0:
			continue
		var tar_v: float = EconomyRules.tariff(cfg, op_i)
		var tr_eff: float = float(tr_i) + (_FastHelpers.gp_market_trade_equiv(gp_cache, m_r) if has_gp else 0.0)
		market_cache[str(mid)] = [
			m_r,
			s_r,
			s_id,
			EconomyRules.trade_mult(cfg, tr_eff),
			float(s_lv.get("military", 0)),
			op_i,
			tar_v,
			1.0 - tar_v,
			Array(s_r.get("wars", []))
		]
		var pslot: Array = money.slot_of("pool:%s" % s_id)
		pool_slots[s_id] = pslot
		sect_slots[s_id] = money.slot_of("sect:%s" % s_id)
		if flow_reserve_mult_f > 0.0:
			var pool_now: float = float(pslot[0].get(pslot[1], 0.0)) if not pslot.is_empty() else 0.0
			var pool_ref: float = maxf(pool_now, float(m_r.get("pool_start_of_season", 0.0)))
			m_r["pool_start_of_season"] = pool_ref
			var comm_est: float = 0.0
			if not heads_by_reg.is_empty() and pool_ref > 0.0 and not m_scale_f.is_empty():
				var want_m: float = 0.0
				for rid_m in m_r.get("regions", {}):
					var hr_v: Variant = heads_by_reg.get(rid_m)
					if hr_v is Array:
						var hr_a: Array = hr_v as Array
						for rl_m in hr_a.size():
							want_m += float(int(hr_a[rl_m])) * m_base_f * float(m_scale_f[mini(rl_m, m_scale_max)])
				if want_m > 0.0:
					comm_est = minf(pool_ref / mid_band_f, want_m)
			elif pool_ref > 0.0:
				comm_est = pool_ref / mid_band_f
			var last_paid: float = maxf(0.0, float(m_r.get("last_comm_paid", 0.0)))
			var floor_m: float = flow_reserve_mult_f * maxf(comm_est, last_paid)
			var persisted_floor: float = maxf(0.0, float(m_r.get("pool_reserve_floor", 0.0)))
			flow_floors[s_id] = maxf(floor_m, persisted_floor)
	var tot_link_goods: float = 0.0
	var tot_tariff: float = 0.0
	var era_trade_mult: float = DynamicAgesEngine.active_modifier(db, "trade_mult", gd)
	var has_era_trade: bool = not is_equal_approx(era_trade_mult, 1.0)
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
		var tm_avg: float = (tm_a + tm_b) * 0.5
		var l_d: float = float(l.d)
		var l_arr: bool = bool(l.get("array", false))
		var reach: float = exp(-l_d / (d_reach_f * tm_avg))
		var safe: float = clampf(
			1.0 - lam_road_f * pow(road_d_f, (float(a_arr[4]) + float(b_arr[4])) * 0.5) * (1.0 - reach), 0.0, 1.0
		)
		var cap_left: float = EconomyRules.link_capacity(cfg, tm_a, tm_b, safe)
		if has_era_trade:
			cap_left *= era_trade_mult
		var tar_a: float = float(a_arr[6])
		var tar_b: float = float(b_arr[6])
		var one_m_tar_a: float = float(a_arr[7])
		var one_m_tar_b: float = float(b_arr[7])
		var tau_raw: float = tau0_f + (tau_arr_f if l_arr else tau_tile_f * l_d / tm_avg)
		if not l_arr and has_gp:
			tau_raw *= _FastHelpers.gp_water_link_tau_mult(gd, db, gp_cache, ma, mb, la_id, lb_id, gp_link_cache)
		if has_era_trade:
			tau_raw /= era_trade_mult
		var one_p_tau: float = 1.0 + tau_raw
		var ma_cls: Dictionary = ma.classes
		var mb_cls: Dictionary = mb.classes
		var pre_a: Dictionary = pre[la_id]
		var pre_b: Dictionary = pre[lb_id]
		var flow_list: Array = []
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
			var kind_k: String = str(clo.get("kind", kind_of_class(k)))
			var eps_k: float = float(eps_map[kind_k])
			var c_ref_k: float = float(c_ref_map.get(kind_k, c_short_f))
			var den: float = (
				eps_k
				* (
					p_lo / (maxf(float(clo.cover), c_short_f) * maxf(float(pre_lo_k.d), d_min_hi))
					+ p_hi / (maxf(float(chi.cover), c_ref_k) * maxf(float(pre_hi_k.d), d_min_hi))
				)
			)
			var fq: float = minf(beta_f * (gap / den), av_lo)
			if fq > 0.0:
				flow_list.append([k, a_is_lo, fq])
				total += fq
		var raw_moved: float = 0.0
		if total > 0.0:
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
				var imp_sid: String = sb_id if a_is_lo else sa_id
				var sl_imp: Array = pool_slots[imp_sid]
				var sl_exp: Array = pool_slots[sa_id] if a_is_lo else pool_slots[sb_id]
				var sl_sect: Array = sect_slots[imp_sid]
				var raw_bal: float = float(sl_imp[0].get(sl_imp[1], 0.0)) if not sl_imp.is_empty() else 0.0
				var imp_floor: float = float(flow_floors.get(imp_sid, 0.0))
				var can: float = maxf(0.0, raw_bal - imp_floor)
				var unit_cost: float = p_a + tar * p_b
				if can < q * unit_cost:
					q = can / maxf(unit_cost, 1e-9)
				if q <= 0.0:
					continue
				var pay_g: float = minf(maxf(0.0, p_a * q), can)
				if pay_g > 0.0 and not sl_imp.is_empty() and not sl_exp.is_empty():
					raw_bal -= pay_g
					can = maxf(0.0, can - pay_g)
					sl_imp[0][sl_imp[1]] = raw_bal
					sl_exp[0][sl_exp[1]] = float(sl_exp[0].get(sl_exp[1], 0.0)) + pay_g
					tot_link_goods += pay_g
				if pay_g > 0.0:
					var fk: String = "flow_ab" if a_is_lo else "flow_ba"
					l[fk] = float(l[fk]) + pay_g
				var pay_t: float = minf(maxf(0.0, tar * p_b * q), can)
				if pay_t > 0.0 and not sl_imp.is_empty() and not sl_sect.is_empty():
					raw_bal -= pay_t
					can = maxf(0.0, can - pay_t)
					sl_imp[0][sl_imp[1]] = raw_bal
					sl_sect[0][sl_sect[1]] = float(sl_sect[0].get(sl_sect[1], 0.0)) + pay_t
					tot_tariff += pay_t
				c_hi["tariff_in"] = float(c_hi.get("tariff_in", 0.0)) + tar * p_b * q
				var p_lo_k: Dictionary = pre_a[k] if a_is_lo else pre_b[k]
				var p_hi_k: Dictionary = pre_b[k] if a_is_lo else pre_a[k]
				p_lo_k["avail"] = maxf(0.0, float(p_lo_k.avail) - q)
				p_lo_k["exp"] = float(p_lo_k.exp) + q
				p_hi_k["imp"] = float(p_hi_k.imp) + q
				raw_moved += q
				var ig: Dictionary = p_hi_k.imp_g
				for g in p_lo_k.ex:
					var ex_v: float = float(p_lo_k.ex[g])
					if ex_v > 0.0:
						ig[g] = float(ig.get(g, 0.0)) + q * ex_v

		# Inter-market crafted-good flows (pills, talismans, artifacts) on open non-war trade links,
		# strictly MoneyLedger-conserved via pool-to-pool payment + importer tariff to sect treasury.
		if bool(l_cfg.get("crafted_enabled", true)) and ma.has("crafted") and mb.has("crafted"):
			var ma_cr: Dictionary = ma.crafted
			var mb_cr: Dictionary = mb.crafted
			var cr_flow_list: Array = []
			var cr_total: float = 0.0
			for ck in ma_cr:
				if not mb_cr.has(ck):
					continue
				var ca_c: Dictionary = ma_cr[ck]
				var cb_c: Dictionary = mb_cr[ck]
				var pa_c: float = float(ca_c.p)
				var pb_c: float = float(cb_c.p)
				var a_is_lo_c: bool = pb_c >= pa_c
				var p_lo_c: float = pa_c if a_is_lo_c else pb_c
				var p_hi_c: float = pb_c if a_is_lo_c else pa_c
				var gap_c: float = p_hi_c * (one_m_tar_b if a_is_lo_c else one_m_tar_a) - p_lo_c * one_p_tau
				if gap_c <= 0.0:
					continue
				var clo_c: Dictionary = ca_c if a_is_lo_c else cb_c
				var chi_c: Dictionary = cb_c if a_is_lo_c else ca_c
				var d_lo_c: float = maxf(float(clo_c.get("d", 0.0)), float(clo_c.get("d_min", 1.0)))
				var av_lo_c: float = maxf(
					0.0,
					float(clo_c.get("stock", 0.0))
					+ float(clo_c.get("out", 0.0))
					- float(clo_c.get("exp_flow", 0.0))
					- d_lo_c
				)
				if av_lo_c <= 0.0:
					continue
				var d_hi_c: float = maxf(float(chi_c.get("d", 0.0)), float(chi_c.get("d_min", 1.0)))
				var kind_c: String = str(clo_c.get("kind", "pill"))
				var eps_c: float = float(eps_map.get(kind_c, 0.7))
				var c_ref_c: float = float(c_ref_map.get(kind_c, c_short_f))
				var den_c: float = (
					eps_c
					* (
						p_lo_c / (maxf(float(clo_c.get("cover", 1.0)), c_short_f) * d_lo_c)
						+ p_hi_c / (maxf(float(chi_c.get("cover", 1.0)), c_ref_c) * d_hi_c)
					)
				)
				if den_c <= 1e-12:
					continue
				var fq_c: float = minf(beta_f * (gap_c / den_c), av_lo_c)
				if fq_c > 0.0:
					cr_flow_list.append([ck, a_is_lo_c, fq_c])
					cr_total += fq_c
			var cap_cr: float = maxf(0.25 * cap_left, cap_left - raw_moved)
			if cr_total > 0.0 and cap_cr > 0.0:
				var sc_c: float = 1.0 if cr_total <= cap_cr else cap_cr / cr_total
				for fl_c in cr_flow_list:
					var q_c: float = float(fl_c[2]) * sc_c
					if q_c <= 0.0:
						continue
					var ck: Variant = fl_c[0]
					var a_is_lo_c: bool = bool(fl_c[1])
					var c_lo_c: Dictionary = ma_cr[ck] if a_is_lo_c else mb_cr[ck]
					var c_hi_c: Dictionary = mb_cr[ck] if a_is_lo_c else ma_cr[ck]
					var p_a_c: float = float(c_lo_c.p)
					var p_b_c: float = float(c_hi_c.p)
					var tar_c: float = tar_b if a_is_lo_c else tar_a
					var imp_sid_c: String = sb_id if a_is_lo_c else sa_id
					var sl_imp_c: Array = pool_slots[imp_sid_c]
					var sl_exp_c: Array = pool_slots[sa_id] if a_is_lo_c else pool_slots[sb_id]
					var sl_sect_c: Array = sect_slots[imp_sid_c]
					var raw_bal_c: float = float(sl_imp_c[0].get(sl_imp_c[1], 0.0)) if not sl_imp_c.is_empty() else 0.0
					var imp_floor_c: float = float(flow_floors.get(imp_sid_c, 0.0))
					var can_c: float = maxf(0.0, raw_bal_c - imp_floor_c)
					var unit_cost_c: float = p_a_c + tar_c * p_b_c
					if can_c < q_c * unit_cost_c:
						q_c = can_c / maxf(unit_cost_c, 1e-9)
					if q_c <= 0.0:
						continue
					var pay_gc: float = minf(maxf(0.0, p_a_c * q_c), can_c)
					if pay_gc > 0.0 and not sl_imp_c.is_empty() and not sl_exp_c.is_empty():
						raw_bal_c -= pay_gc
						can_c = maxf(0.0, can_c - pay_gc)
						sl_imp_c[0][sl_imp_c[1]] = raw_bal_c
						sl_exp_c[0][sl_exp_c[1]] = float(sl_exp_c[0].get(sl_exp_c[1], 0.0)) + pay_gc
						tot_link_goods += pay_gc
						var fk_c: String = "flow_ab" if a_is_lo_c else "flow_ba"
						l[fk_c] = float(l[fk_c]) + pay_gc
					var pay_tc: float = minf(maxf(0.0, tar_c * p_b_c * q_c), can_c)
					if pay_tc > 0.0 and not sl_imp_c.is_empty() and not sl_sect_c.is_empty():
						raw_bal_c -= pay_tc
						can_c = maxf(0.0, can_c - pay_tc)
						sl_imp_c[0][sl_imp_c[1]] = raw_bal_c
						sl_sect_c[0][sl_sect_c[1]] = float(sl_sect_c[0].get(sl_sect_c[1], 0.0)) + pay_tc
						tot_tariff += pay_tc
					c_lo_c["exp_flow"] = float(c_lo_c.get("exp_flow", 0.0)) + q_c
					c_hi_c["imp_flow"] = float(c_hi_c.get("imp_flow", 0.0)) + q_c
	if tot_link_goods > 0.0:
		money.book_moved("link_goods", tot_link_goods)
	if tot_tariff > 0.0:
		money.book_moved("tariff", tot_tariff)


static func _local_prices(
	gd: GameData, db: WorldDB, m: Dictionary, x: Dictionary, tot_value: Dictionary, tot_d: Dictionary
) -> void:
	var cfg: Dictionary = gd.file(FILE)
	var mem: float = float(cfg.local.pl_mem)
	var band: float = float(cfg.local.loc_band)
	var lo_f: float = 1.0 - band
	var hi_f: float = 1.0 + band
	var bmix_m: Dictionary = cfg.classes.bmix
	var eps_m: Dictionary = cfg.classes.eps
	var m_classes: Dictionary = m.classes
	var n_ci: int = m_classes.size()
	var ci_cid: PackedStringArray = _lp_ci_cid
	_lp_ci_cid = PackedStringArray()
	var ci_kidx: PackedInt32Array = _lp_ci_kidx
	_lp_ci_kidx = PackedInt32Array()
	var ci_p: PackedFloat64Array = _lp_ci_p
	_lp_ci_p = PackedFloat64Array()
	var ci_inv_rho: PackedFloat64Array = _lp_ci_inv_rho
	_lp_ci_inv_rho = PackedFloat64Array()
	var ci_bs: PackedFloat64Array = _lp_ci_bs
	_lp_ci_bs = PackedFloat64Array()
	var ci_negeps: PackedFloat64Array = _lp_ci_negeps
	_lp_ci_negeps = PackedFloat64Array()
	var ci_w: PackedFloat64Array = _lp_ci_w
	_lp_ci_w = PackedFloat64Array()
	var ci_plo: PackedFloat64Array = _lp_ci_plo
	_lp_ci_plo = PackedFloat64Array()
	var ci_phi: PackedFloat64Array = _lp_ci_phi
	_lp_ci_phi = PackedFloat64Array()
	var k_names: PackedStringArray = _lp_k_names
	_lp_k_names = PackedStringArray()
	var kw_num: PackedFloat64Array = _lp_kw_num
	_lp_kw_num = PackedFloat64Array()
	var kw_den: PackedFloat64Array = _lp_kw_den
	_lp_kw_den = PackedFloat64Array()
	var need_k: PackedFloat64Array = _lp_need_k
	_lp_need_k = PackedFloat64Array()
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
		var ki: int
		if k_to_idx.has(k):
			ki = int(k_to_idx[k])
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
						sell_pl = float((tv_d as Dictionary).get("sell", 0.0))
						buy_pl = float((tv_d as Dictionary).get("buy", 0.0))
						trades[cid] = {"buy": buy_pl * mem, "sell": sell_pl * mem}
				var bal: float = ((float(rx_val[cid]) + sell_pl + 1.0) / (d_r + buy_pl + 1.0)) * ci_inv_rho[i]
				lp = snappedf(clampf(cp * pow(bal, ci_negeps[i] * one_m_acc), ci_plo[i], ci_phi[i]), 0.000001)
			p_loc[cid] = lp
			kw_num[ki] += ci_w[i] * lp
			kw_den[ki] += ci_w[i]
		for ki in n_k:
			if kw_den[ki] > 0.0:
				p_loc[k_names[ki]] = snappedf(kw_num[ki] / maxf(kw_den[ki], 1e-12), 0.000001)
		rm["p_loc"] = p_loc
		rm["d_r"] = d_own
		rm["acc"] = acc_r
		if has_trades:
			rm["trades"] = trades
		var r_v: Variant = (x_reg_recs as Dictionary).get(rid) if has_rrecs else null
		(r_v as Dictionary if r_v != null else db.get_record("regions", rid))["price_index"] = p_loc
	_lp_ci_cid = ci_cid
	_lp_ci_kidx = ci_kidx
	_lp_ci_p = ci_p
	_lp_ci_inv_rho = ci_inv_rho
	_lp_ci_bs = ci_bs
	_lp_ci_negeps = ci_negeps
	_lp_ci_w = ci_w
	_lp_ci_plo = ci_plo
	_lp_ci_phi = ci_phi
	_lp_k_names = k_names
	_lp_kw_num = kw_num
	_lp_kw_den = kw_den
	_lp_need_k = need_k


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


static func _world_shares(db: WorldDB, markets: Array = []) -> void:
	if markets.is_empty():
		markets = _sorted_markets(db)
	var tot := {}
	for m in markets:
		for cid in m.classes:
			if not tot.has(cid):
				tot[cid] = {}
			var tot_c: Dictionary = tot[cid]
			var c_pool: Dictionary = (m.classes[cid] as Dictionary).pool
			for g in c_pool:
				var v: float = float(c_pool[g])
				if v != 0.0:
					tot_c[g] = float(tot_c.get(g, 0.0)) + v
	var out := {"id": "mk_world_shares"}
	for cid in tot:
		var tot_c: Dictionary = tot[cid]
		# Sum goods in canonical ascending string order matching `world_economy_solver.hpp:832-837`
		# (where `_native_econ_meta` builds `good_list` via `cand_sorted.sort()`).
		var goods_sorted: Array = tot_c.keys()
		goods_sorted.sort()
		var s: float = 0.0
		for g in goods_sorted:
			s += float(tot_c[g])
		var sh := {}
		var inv_s: float = 1.0 / s if s > 0.0 else 0.0
		for g in goods_sorted:
			var wv: float = float(tot_c[g]) * inv_s
			if wv > 0.0:
				sh[g] = wv
		out[cid] = sh
	db.put(TABLE, out)


## The local price of class or kind [param k] in region [param region_id] (1.0 before its market has ticked; rule 11).
static func local_price(db: WorldDB, region_id: String, k: String) -> float:
	return float(db.get_record("regions", region_id).get("price_index", {}).get(k, 1.0))


## Records the player's trade of [param value] base value of class [param k] in a region (rule 16, Formula L1's
## buy_pl / sell_pl and Formula G's P_eff): [param buy] true for a purchase.
static func record_player_trade(
	_gd: GameData, db: WorldDB, region_id: String, k: String, value: float, buy: bool, good: String = ""
) -> void:
	var mid: String = market_of_region(db, db.get_record("regions", region_id))
	if mid == "":
		return
	var m: Dictionary = db.get_record(TABLE, mid)
	var side: String = "buy" if buy else "sell"
	if not m.player.has(side):
		m.player[side] = {}
	m.player[side][k] = float(m.player[side].get(k, 0.0)) + value
	if good != "":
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
