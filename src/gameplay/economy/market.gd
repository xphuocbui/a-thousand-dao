class_name Market
extends RefCounted
## Phường thị trading. Each market place holds a generated stock (items owned by
## "market:<place id>") that restocks yearly. On the continent, prices follow Regional Economy & Trade Formula G at the
## shop's region's local price ([WorldEconomy]) and the money moves through the market's commons pool
## ([MoneyLedger]); elsewhere value x buy_markup when buying, value x sell_ratio when selling, both nudged by Mị lực.
## Data: session_actions.json (market).
##
## Usage:
## [codeblock]
## var m := Market.new(gd, db, items)
## m.ensure_stock(rng, place_id, year, realm_index)
## for it in m.stock(place_id): print(m.buy_price(c, sheet, it), " ", it.name)
## var r: Dictionary = m.buy(c, sheet, place_id, item_id)
## [/codeblock]

var _gd: GameData
var _db: WorldDB
var _items: ItemFactory
var _barred_herbs_set: Dictionary = {}
var _barred_herbs_ready: bool = false

## Static per-GameData cache of read-only Tier-1 shelf pools (validated via is_same(instance_from_id(id), gd), zero WeakRef).
static var _stock_pools_gd_id: int = 0
static var _stock_pools_cache: Dictionary = {}


static func _fail(reason: String, msg: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"ok": false, "reason": reason, "message": msg}
	out.merge(extra, true)
	return out


static func _fail_code(reason: String, msg: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"ok": false, "reason": reason, "code": reason, "message": msg}
	out.merge(extra, true)
	return out


func _sorted_file_keys(file_name: String, field: String) -> Array:
	if _gd.registry == null or not _gd.registry.has_file(file_name):
		return []
	var out: Array = (_gd.file(file_name).get(field, {}) as Dictionary).keys()
	out.sort()
	return out


func _get_static_stock_pools() -> Dictionary:
	var gid: int = _gd.get_instance_id()
	if (
		_stock_pools_gd_id == gid
		and not _stock_pools_cache.is_empty()
		and is_instance_id_valid(_stock_pools_gd_id)
		and is_same(instance_from_id(_stock_pools_gd_id), _gd)
	):
		return _stock_pools_cache
	var r_cnt: int = maxi(1, _gd.realms().size())
	var max_r: int = r_cnt - 1
	var pill_buckets: Array = []
	var tal_buckets: Array = []
	for _i in r_cnt:
		pill_buckets.append([])
		tal_buckets.append([])
	for r in _gd.recipes():
		if not (r is Dictionary):
			continue
		var eff: Dictionary = r.get("effect", {}) as Dictionary if r.get("effect", null) is Dictionary else {}
		if str(eff.get("type", "")) == "breakthrough" or eff.has("max_uses"):
			continue
		var r_tier: int = clampi(
			int(r["tier"]) if r.has("tier") else CraftEconomy.tier_of(_gd, float(r.get("price", 1))) - 1, 0, max_r
		)
		(pill_buckets[r_tier] as Array).append(r)

	var pat_pool: Array = []
	var has_tals: bool = false
	if _gd.registry != null and _gd.registry.has_file("crafting_talismans"):
		var tal_list: Array = Array(_gd.file("crafting_talismans").get("talismans", []))
		has_tals = not tal_list.is_empty()
		for t_v in tal_list:
			if not (t_v is Dictionary):
				continue
			var t_def: Dictionary = t_v as Dictionary
			var tid: String = str(t_def.get("id", ""))
			if (
				tid == ""
				or tid == "pha_canh"
				or bool(t_def.get("is_phu_bao", false))
				or not bool(t_def.get("market_shelved", true))
			):
				continue
			if bool(t_def.get("requires_pattern", false)):
				var t_hint: int = (
					clampi(int(t_def.get("fixed_tier", 1)), 0, max_r)
					if (str(t_def.get("tier_mode", "")) == "fixed" and t_def.get("fixed_tier", null) != null)
					else 1
				)
				var pat_r: int = clampi(t_hint + 1, 2, 5)
				if pat_r >= 2 and pat_r <= 3:
					pat_pool.append({"id": tid, "tier_hint": t_hint})
				continue
			if str(t_def.get("tier_mode", "scaled")) == "fixed":
				var ft_v: Variant = t_def.get("fixed_tier", null)
				if ft_v != null:
					(tal_buckets[clampi(int(ft_v), 0, max_r)] as Array).append(t_def)
			else:
				for ti in r_cnt:
					(tal_buckets[ti] as Array).append(t_def)
		pat_pool.sort_custom(func(a, b): return str(a.id) < str(b.id))

	var bp_pool: Array = []
	if _gd.registry != null and _gd.registry.has_file("items_named"):
		for n_v in Array(_gd.file("items_named").get("named", [])):
			if n_v is Dictionary:
				var nd: Dictionary = n_v as Dictionary
				var nid: String = str(nd.get("id", ""))
				if nid != "" and int(nd.get("grade", -1)) == 1 and _items.is_craftable_named(nid):
					bp_pool.append(nid)
		bp_pool.sort()

	var dm_pool: Array = []
	if _gd.registry != null and _gd.registry.has_file("crafting_diagrams"):
		for d_v in Array(_gd.file("crafting_diagrams").get("diagrams", [])):
			if d_v is Dictionary:
				var dd: Dictionary = d_v as Dictionary
				var did: String = str(dd.get("id", ""))
				if did != "" and did != "truong_xa" and int(dd.get("grade", 99)) <= 1:
					dm_pool.append(did)
		dm_pool.sort()

	_stock_pools_cache = {
		"pill_buckets": pill_buckets,
		"tal_buckets": tal_buckets,
		"has_tals": has_tals,
		"bp_pool": bp_pool,
		"dm_pool": dm_pool,
		"pat_pool": pat_pool,
		"fam_pool": _sorted_file_keys("creatures_linh_thu", "beast_families"),
		"sp_pool": _sorted_file_keys("creatures_linh_trung", "species"),
	}
	_stock_pools_gd_id = gid
	return _stock_pools_cache


func _init(gd: GameData, db: WorldDB, items: ItemFactory) -> void:
	_gd = gd
	_db = db
	_items = items


func _get_barred_herbs_set() -> Dictionary:
	if not _barred_herbs_ready:
		_barred_herbs_set.clear()
		for bh in breakthrough_main_herbs(_gd):
			_barred_herbs_set[str(bh)] = true
		_barred_herbs_ready = true
	return _barred_herbs_set


func _add_stock_item(item: Dictionary, owner: String) -> void:
	if not item.is_empty():
		item["owner_id"] = owner
		_db.add("items", item)


## Owner id used for a place's stock.
static func owner_of(place_id: String) -> String:
	return "market:" + place_id


## Each breakthrough recipe's main herb: the ingredient with the most herb-years (qty x min_age).
## Random stock never holds these (canh-gioi.md Formulas D, decision 2026-11-05).
static func breakthrough_main_herbs(gd: GameData) -> Array:
	var out: Array = []
	for r in gd.recipes():
		if r.effect.type != "breakthrough":
			continue
		var main: String = ""
		var most: float = -1.0
		for ing in r.ingredients:
			if not Alchemy.is_herb_entry(ing):
				continue
			var years: float = float(ing.qty) * float(ing.min_age)
			if years > most:
				most = years
				main = str(ing.herb)
		if not out.has(main):
			out.append(main)
	return out


## Regenerates Tier-1 shelf stock if the place has a market and the stock is older than the restock period.
## Draws exclusively from the ADR-0002 per-life keyed stream `mkt_stock:<game_seed>:<place_id>:<year>`
## (zero draws from [param rng]; [param realm_index] is kept for caller compatibility and never scales shelves).
func ensure_stock(
	rng: RandomNumberGenerator,
	place_id: String,
	year: int,
	_realm_index: int = 0,
	root: LinhCan = null,
	game_seed: Variant = null
) -> void:
	var place: Dictionary = _db.get_record("places", place_id)
	if place.is_empty() or not bool(place.get("market", false)):
		return
	restock_raw(place_id)
	var cfg: Dictionary = _gd.session().market
	if place.has("stock_year") and year - int(place.stock_year) < int(cfg.get("restock_every_years", 1)):
		return
	var on_continent: bool = (
		_db.count(WorldEconomy.TABLE) > 0
		and not _shop_ctx({"kind": "herb", "template": "ngung_khi_thao"}, place).is_empty()
	)
	for old in stock(place_id):
		if bool(old.get("shelf_protected", false)) or bool(old.get("reserved", false)):
			continue
		if on_continent and str(old.get("kind", "")) in ["herb", "material"]:
			continue
		_db.remove("items", str(old.id))
	var srng := RandomNumberGenerator.new()
	srng.seed = RngUtils.stable_hash("mkt_stock:%d:%s:%d" % [_resolve_game_seed(rng, game_seed), place_id, year])
	var owner: String = owner_of(place_id)
	var barred: Array = breakthrough_main_herbs(_gd)

	# Track 1 off-continent fallback: raw herbs & materials when WorldEconomy is absent (or marketless region).
	if not on_continent:
		var herb_rmax: int = int(cfg.get("stock_herb_rarity_max", 4))
		var herbs: Array = _gd.herbs().filter(
			func(t): return int(t.get("rarity", 99)) <= herb_rmax and not barred.has(str(t.id))
		)
		if not herbs.is_empty():
			var h_weights: Array = herbs.map(
				func(x): return {"id": str(x.id), "weight": 1.0 / maxf(1.0, float(x.get("rarity", 1)))}
			)
			var max_age: float = float(cfg.get("aged_herb_max_years", 60.0))
			for _i in int(cfg.get("stock_herbs", 6)):
				_add_stock_item(
					_items.herb(
						str(RngUtils.weighted_pick(srng, h_weights).id), RngUtils.range_f(srng, [0.0, max_age])
					),
					owner
				)
		var mat_rmax: int = int(cfg.get("stock_material_rarity_max", 2))
		var mats: Array = _gd.materials().filter(
			func(m_rec):
				return int(m_rec.get("rarity", 99)) <= mat_rmax and str(m_rec.get("id", "")) != "linh_thach_khoang"
		)
		if not mats.is_empty():
			var mat_qmax: int = maxi(1, int(cfg.get("stock_material_qty_max", 3)))
			for _i in int(cfg.get("stock_materials", 4)):
				_add_stock_item(
					_items.material(str(RngUtils.pick(srng, mats).id), srng.randi_range(1, mat_qmax)), owner
				)

	# Track 2: Settlement-tiered yearly Tier-1 shelves (market.md Rule 4 & Formula F3).
	var place_kind: String = str(place.get("kind", ""))
	var profiles: Dictionary = (
		cfg.get("by_place_kind", {}) as Dictionary if cfg.get("by_place_kind", null) is Dictionary else {}
	)
	var prof: Dictionary = profiles.get(place_kind, profiles.get("town", {})) as Dictionary

	# 1. Common rolled gear: strictly T0-T1, grade <= 2, zero named/unique.
	var max_gear_tier: int = clampi(int(cfg.get("common_gear_max_tier", 1)), 0, 1)
	var max_gear_grade: int = clampi(int(cfg.get("common_gear_max_grade", 2)), 0, 2)
	var gear_weights: Array = Array(prof.get("gear_tier_weights", [75, 25] if place_kind == "village" else [45, 55]))
	for _i in int(prof.get("common_gear", 0)):
		var g_tier: int = clampi(_roll_weighted_index(srng, gear_weights), 0, max_gear_tier)
		var g_grade: int = clampi(_items.roll_grade(srng, max_gear_grade), 0, max_gear_grade)
		_add_stock_item(_items.artifact(srng, g_tier, g_grade), owner)

	var max_c_tier: int = clampi(int(prof.get("max_tier_consumable", 1)), 0, maxi(0, _gd.realms().size() - 1))
	var c_weights: Array = Array(prof.get("consumable_tier_weights", [65, 35]))
	var pools: Dictionary = _get_static_stock_pools()

	# 2. Repeatable pills
	var gp_tr_depth: int = (
		int(floor(GreatProjects.region_trade_equiv(_gd, _db, str(place.get("region_id", "")))))
		if _db.count(GreatProjects.TABLE) > 0
		else 0
	)
	var pill_count: int = int(prof.get("pills", 0)) + gp_tr_depth
	if pill_count > 0:
		var pill_buckets: Array = pools.pill_buckets
		var pq_max: int = maxi(0, int(cfg.get("stock_pill_quality_max", 1)))
		var pqty_max: int = maxi(1, int(cfg.get("stock_pill_qty_max", 3)))
		for _i in pill_count:
			var t: int = _pick_nonempty_bucket_tier(srng, c_weights, max_c_tier, pill_buckets)
			if t >= 0:
				_add_stock_item(
					_items.pill(
						str(RngUtils.pick(srng, pill_buckets[t]).id),
						srng.randi_range(0, pq_max),
						srng.randi_range(1, pqty_max)
					),
					owner
				)

	# 3. Normal talismans
	var tal_count: int = int(prof.get("talismans", 0))
	if tal_count > 0 and bool(pools.has_tals):
		var tal_buckets: Array = pools.tal_buckets
		var tqty_max: int = maxi(1, int(cfg.get("stock_talisman_qty_max", 3)))
		for _i in tal_count:
			var t: int = _pick_nonempty_bucket_tier(srng, c_weights, max_c_tier, tal_buckets)
			if t >= 0:
				_add_stock_item(
					_items.talisman(str(RngUtils.pick(srng, tal_buckets[t]).id), srng.randi_range(1, tqty_max), t),
					owner
				)

	# 4. Common cong_phap manuals
	var cp_count: int = int(prof.get("cong_phap", 0)) + GreatProjects.archive_extra_slots(_gd, _db, place)
	var seat_acc_vars: Array = []
	if place_kind in ["great_seat", "sect_hall"]:
		var seat_sid: String = str(place.get("sect_id", place.get("holder", "")))
		var seat_sect: Dictionary = _db.get_record("sects", seat_sid) if seat_sid != "" else {}
		if not seat_sect.is_empty():
			seat_acc_vars = SectAdmission.accepted_variants_of(_gd, seat_sect)
	if cp_count > 0 or not seat_acc_vars.is_empty():
		var cp_tiers: Array = _unique_clamped_ints(Array(_gd.cong_phap_file().get("commons_tiers", [0, 1])), 0, 1)
		if cp_tiers.is_empty():
			cp_tiers = [0, 1]
		var sec_chance: float = float(cfg.get("stock_secret_art_chance", 0.3))
		for _i in cp_count:
			var cp_tier: int = int(RngUtils.pick(srng, cp_tiers))
			var cp_kind: String = "secret" if RngUtils.chance(srng, sec_chance) else "main"
			_add_stock_item(_items.cong_phap(srng, cp_tier, [], "", {"kind": cp_kind, "root": root}), owner)
		for av_v in seat_acc_vars:
			var av_tier: int = int(RngUtils.pick(srng, cp_tiers))
			var av_kind: String = "secret" if RngUtils.chance(srng, sec_chance) else "main"
			_add_stock_item(
				_items.cong_phap(
					srng, av_tier, [str(av_v)], "", {"kind": av_kind, "root": root, "force_generated": true}
				),
				owner
			)

	# 5-10. Chance-gated specialty shelf pools (preserving exact RNG draw order).
	_stock_chance_pool(
		srng,
		owner,
		prof,
		"artifact_blueprint_count",
		"artifact_blueprint_chance",
		pools.bp_pool,
		func(): return _items.artifact_blueprint(str(RngUtils.pick(srng, pools.bp_pool)), 1)
	)
	_stock_chance_pool(
		srng,
		owner,
		prof,
		"diagram_manual_count",
		"diagram_manual_chance",
		pools.dm_pool,
		func(): return _items.diagram_manual(str(RngUtils.pick(srng, pools.dm_pool)))
	)
	_stock_chance_pool(
		srng,
		owner,
		prof,
		"talisman_pattern_count",
		"talisman_pattern_chance",
		pools.pat_pool,
		func():
			var pp: Dictionary = RngUtils.pick(srng, pools.pat_pool)
			return _items.talisman_pattern(str(pp.id), int(pp.tier_hint), false)
	)
	var stor_rarities: Array = _unique_clamped_ints(Array(prof.get("storage_rarities", [])), 1, 2)
	_stock_chance_pool(
		srng,
		owner,
		prof,
		"storage_count",
		"storage_chance",
		stor_rarities,
		func(): return _items.storage(int(RngUtils.pick(srng, stor_rarities)))
	)
	var egg_rmax: int = mini(2, int(prof.get("beast_egg_rarity_max", 2)))
	if egg_rmax >= 1:
		_stock_chance_pool(
			srng,
			owner,
			prof,
			"beast_egg_count",
			"beast_egg_chance",
			pools.fam_pool,
			func():
				var fid: String = str(RngUtils.pick(srng, pools.fam_pool))
				return _items.beast_egg(fid, srng.randi_range(1, egg_rmax))
		)
	_stock_chance_pool(
		srng,
		owner,
		prof,
		"insect_brood_count",
		"insect_brood_chance",
		pools.sp_pool,
		func(): return _items.insect_brood(str(RngUtils.pick(srng, pools.sp_pool)), 0)
	)

	place["stock_year"] = year


func _stock_chance_pool(
	srng: RandomNumberGenerator,
	owner: String,
	prof: Dictionary,
	count_k: String,
	chance_k: String,
	pool: Array,
	make_fn: Callable
) -> void:
	var cnt: int = int(prof.get(count_k, 0))
	var ch: float = float(prof.get(chance_k, 0.0))
	if cnt <= 0 or ch <= 0.0 or pool.is_empty():
		return
	for _i in cnt:
		if RngUtils.chance(srng, ch):
			_add_stock_item(make_fn.call(), owner)


static func _pick_nonempty_bucket_tier(
	srng: RandomNumberGenerator, weights: Array, max_tier: int, buckets: Array
) -> int:
	var t: int = clampi(_roll_weighted_index(srng, weights), 0, max_tier)
	while t > 0 and (buckets[t] as Array).is_empty():
		t -= 1
	return -1 if (buckets[t] as Array).is_empty() else t


static func _unique_clamped_ints(arr: Array, lo: int, hi: int) -> Array:
	var out: Array = []
	for v in arr:
		var vi: int = int(v)
		if vi >= lo and vi <= hi and not out.has(vi):
			out.append(vi)
	return out


func _resolve_game_seed(rng: RandomNumberGenerator, game_seed: Variant) -> int:
	if game_seed != null:
		return int(game_seed)
	if _db.has_record("world", "w_meta"):
		var ms: String = str(_db.get_record("world", "w_meta").get("seed", ""))
		if ms != "":
			return int(ms) if ms.is_valid_int() else int(RngUtils.stable_hash(ms))
	return int(rng.seed) if rng != null else 0


static func _roll_weighted_index(r: RandomNumberGenerator, weights: Array) -> int:
	if weights.is_empty():
		return 0
	var total: float = 0.0
	for w in weights:
		total += maxf(0.0, float(w))
	if total <= 0.0:
		return 0
	var u: float = r.randf() * total
	var acc: float = 0.0
	for i in weights.size():
		acc += maxf(0.0, float(weights[i]))
		if u < acc:
			return i
	return weights.size() - 1


## Resolves and caches `m["primary_market_place_id"]` for market [param m] (spirit-beasts.md Rule 6,
## market.md Rule 4): returns `m.hub_place_id` when that hub has `market == true`, else the highest-`w_place`
## `place.market == true` settlement in `m.id`, tie-broken by shortest Euclidean distance to `m.hub_tile`
## then `place_id` ascending. Pass [param force] = true after territory/hub changes to recompute.
static func resolve_primary_market_place(gd: GameData, db: WorldDB, m: Dictionary, force: bool = false) -> String:
	if m.is_empty():
		return ""
	var mid: String = str(m.get("id", ""))
	var hub_id: String = str(m.get("hub_place_id", ""))
	if not force:
		var cached: String = str(m.get("primary_market_place_id", ""))
		if cached != "":
			var cp: Dictionary = db.get_record("places", cached)
			if not cp.is_empty() and bool(cp.get("market", false)):
				if (
					cached == hub_id
					or WorldEconomy.market_of_region(db, db.get_record("regions", str(cp.get("region_id", "")))) == mid
				):
					return cached
	if hub_id != "":
		var hub: Dictionary = db.get_record("places", hub_id)
		if not hub.is_empty() and bool(hub.get("market", false)):
			m["primary_market_place_id"] = hub_id
			return hub_id
	var w_map: Dictionary = gd.file(WorldEconomy.FILE).get("shop", {}).get("w_place", {})
	var hub_tile: Array = Array(m.get("hub_tile", [0, 0]))
	var hx: float = float(hub_tile[0]) if hub_tile.size() >= 2 else 0.0
	var hy: float = float(hub_tile[1]) if hub_tile.size() >= 2 else 0.0
	var best_id: String = ""
	var best_w: float = -1.0
	var best_dist_sq: float = INF
	var candidates: Array = []
	var reg_map: Variant = m.get("regions", null)
	if reg_map is Dictionary and not (reg_map as Dictionary).is_empty():
		for rid in reg_map as Dictionary:
			for pid_v in Array(db.get_record("regions", str(rid)).get("places", [])):
				var p_rec: Dictionary = db.get_record("places", str(pid_v))
				if not p_rec.is_empty() and bool(p_rec.get("market", false)):
					candidates.append(p_rec)
	if candidates.is_empty():
		for p in db.all("places"):
			if (
				bool(p.get("market", false))
				and WorldEconomy.market_of_region(db, db.get_record("regions", str(p.get("region_id", "")))) == mid
			):
				candidates.append(p)
	for p in candidates:
		var pid: String = str(p.get("id", ""))
		var pw: float = float(w_map.get(str(p.get("kind", "")), 1.0))
		var dist_sq: float = _tile_dist_sq(p.get("tile", null), hx, hy)
		var better: bool = best_id == "" or pw > best_w + 1e-9
		if not better and absf(pw - best_w) <= 1e-9:
			better = (
				dist_sq < best_dist_sq - 1e-9
				or (
					((is_inf(dist_sq) and is_inf(best_dist_sq)) or absf(dist_sq - best_dist_sq) <= 1e-9)
					and pid < best_id
				)
			)
		if better:
			best_id = pid
			best_w = pw
			best_dist_sq = dist_sq
	m["primary_market_place_id"] = best_id
	return best_id


static func _tile_dist_sq(tile_v: Variant, ox: float, oy: float) -> float:
	if tile_v is Array and (tile_v as Array).size() >= 2:
		var dx: float = float((tile_v as Array)[0]) - ox
		var dy: float = float((tile_v as Array)[1]) - oy
		return dx * dx + dy * dy
	return INF


## Regional Economy & Trade's restock (Edge Cases, AC-RE-35; Trade Goods rules 8 and 10; spirit-beasts.md Rule 6):
## once a season a continent place's raw shelf is rebuilt as a view of its market's pools: each shelved non-breakthrough
## good at the place's share of the pool by settlement weight, in whole units, herbs at their mature age (capped at
## shelf.herb_max items and material_max units a good). On the market's resolved `primary_market_place_id`, any
## non-breakthrough good with `pool[g] >= unit_value` is guaranteed at least 1 shelved unit (`units = maxi(1, units)`).
## A view, not a withdrawal: the pool changes only through the player's trades (Formula B's buy_pl).
func restock_raw(place_id: String) -> void:
	var place: Dictionary = _db.get_record("places", place_id)
	if place.is_empty() or not bool(place.get("market", false)) or _db.count(WorldEconomy.TABLE) == 0:
		return
	var mid: String = WorldEconomy.market_of_region(_db, _db.get_record("regions", str(place.get("region_id", ""))))
	if mid == "":
		return
	var m: Dictionary = _db.get_record(WorldEconomy.TABLE, mid)
	if m.is_empty():
		return
	var m_season: int = int(m.get("season", 0))
	if int(place.get("shelf_season", -1)) == m_season:
		return
	place["shelf_season"] = m_season
	var owner: String = owner_of(place_id)
	var old_herbs: Dictionary = {}
	var old_mats: Dictionary = {}
	for old in _db.items_of(owner):
		if bool(old.get("reserved", false)) or bool(old.get("shelf_protected", false)):
			continue
		var okind: String = str(old.get("kind", ""))
		if okind == "herb" or okind == "material":
			var bucket: Dictionary = old_herbs if okind == "herb" else old_mats
			var otpl: String = str(old.get("template", ""))
			if not bucket.has(otpl):
				bucket[otpl] = []
			(bucket[otpl] as Array).append(old)
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var w: Dictionary = cfg.shop.w_place
	var tot_w: float = 0.0
	var used_reg_places: bool = false
	for rid in m.get("regions", {}):
		var rp_v: Variant = _db.get_record("regions", str(rid)).get("places", null)
		if rp_v is Array and not (rp_v as Array).is_empty():
			used_reg_places = true
			for pid_v in rp_v as Array:
				var p: Dictionary = _db.get_record("places", str(pid_v))
				if not p.is_empty() and bool(p.get("market", false)):
					tot_w += float(w.get(str(p.get("kind", "")), 1.0))
	if not used_reg_places:
		for p in _db.all("places"):
			if (
				bool(p.get("market", false))
				and WorldEconomy.market_of_region(_db, _db.get_record("regions", str(p.get("region_id", "")))) == mid
			):
				tot_w += float(w.get(str(p.get("kind", "")), 1.0))
	var share: float = float(w.get(str(place.get("kind", "")), 1.0)) / maxf(tot_w, 1.0)
	var barred_set: Dictionary = _get_barred_herbs_set()
	var is_primary: bool = place_id == resolve_primary_market_place(_gd, _db, m)
	var uv_map: Dictionary = TradeGoods.unit_value_map(_gd)
	var herb_max: int = int(cfg.shelf.herb_max)
	var mat_max: int = int(cfg.shelf.material_max)
	var want_herbs: Dictionary = {}
	var want_mats: Dictionary = {}
	for cid in m.classes:
		var pool: Dictionary = m.classes[cid].pool
		for g in pool:
			var pval: float = float(pool[g])
			if pval <= 0.0:
				continue
			var gs: String = str(g)
			if barred_set.has(gs):
				continue
			var v: float = float(uv_map.get(gs, 0.0))
			if v <= 0.0:
				v = TradeGoods.unit_value(_gd, gs)
			if pval < v:
				continue
			var units: int = int(floor(share * pval / v))
			if is_primary and units < 1:
				units = 1
			if units <= 0:
				continue
			if not _gd.herb(gs).is_empty():
				want_herbs[gs] = mini(units, herb_max)
			elif not _gd.material(gs).is_empty():
				want_mats[gs] = mini(units, mat_max)
	for old_tpl in old_herbs:
		var arr: Array = old_herbs[old_tpl]
		var target_n: int = int(want_herbs.get(old_tpl, 0))
		for idx in range(maxi(0, target_n), arr.size()):
			_db.remove("items", str(arr[idx].id))
	var add_herbs: Array = []
	for gs in want_herbs:
		var target_n: int = int(want_herbs[gs])
		var kept: int = 0
		if old_herbs.has(gs):
			var arr: Array = old_herbs[gs]
			kept = mini(arr.size(), target_n)
			var mat_age_k: float = float(_gd.herb(gs).get("mature_years", 1))
			for idx in kept:
				arr[idx]["age"] = mat_age_k
				arr[idx]["plot"] = -1
		if kept < target_n:
			add_herbs.append(gs)
	if not add_herbs.is_empty():
		add_herbs.sort()
		for gs in add_herbs:
			var target_n: int = int(want_herbs[gs])
			var kept: int = mini((old_herbs[gs] as Array).size(), target_n) if old_herbs.has(gs) else 0
			var h_def: Dictionary = _gd.herb(gs)
			var age_val: float = maxf(float(h_def.get("mature_years", 1)), 0.0)
			var h_els: Array = ItemFactory.herb_elements(h_def)
			for _i in range(kept, target_n):
				(
					_db
					. add(
						"items",
						{
							"kind": "herb",
							"template": gs,
							"name": h_def.get("name", gs),
							"element": h_def.get("element", ""),
							"elements": h_els.duplicate(),
							"age": age_val,
							"rarity": int(h_def.get("rarity", 1)),
							"owner_id": owner,
							"plot": -1,
						}
					)
				)
	for old_mtpl in old_mats:
		var arr_m: Array = old_mats[old_mtpl]
		var target_q: int = int(want_mats.get(old_mtpl, 0))
		if target_q <= 0:
			for m_rec in arr_m:
				_db.remove("items", str(m_rec.id))
		else:
			(arr_m[0] as Dictionary)["qty"] = target_q
			for idx in range(1, arr_m.size()):
				_db.remove("items", str(arr_m[idx].id))
	var add_mats: Array = []
	for gs_m in want_mats:
		if not old_mats.has(gs_m):
			add_mats.append(gs_m)
	if not add_mats.is_empty():
		add_mats.sort()
		for gs_m in add_mats:
			_add_stock_item(_items.material(gs_m, int(want_mats[gs_m])), owner)


## True iff [param item] is strictly banned from NPC purchase, barter, looting, or auctioning
## (Rule 18 unbought `shelf_protected: true` par manuals; market.md Rule 5, AC-MK-06, AC-NB-19).
static func is_npc_trade_banned(item: Dictionary) -> bool:
	return bool(item.get("shelf_protected", false))


## True iff an NPC may acquire [param item] (inverse of [method is_npc_trade_banned]).
static func can_npc_acquire(item: Dictionary) -> bool:
	return not is_npc_trade_banned(item)


## Collects all item IDs referenced in [param npc]'s `talisman_pouch` (supporting both String IDs and
## `{item_id}` / `{id}` entries) plus any `slotted_phu_bao.item_id` (`#30` Rule 9, npc-builds.md Rule 9b/10).
static func talisman_pouch_ids(npc: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if npc.is_empty():
		return out
	var raw_pouch: Variant = npc.get("talisman_pouch", null)
	if raw_pouch is Array:
		for entry in raw_pouch as Array:
			var eid: String = (
				str((entry as Dictionary).get("item_id", (entry as Dictionary).get("id", "")))
				if entry is Dictionary
				else str(entry)
			)
			if eid != "" and not out.has(eid):
				out.append(eid)
	elif raw_pouch is Dictionary:
		for k in (raw_pouch as Dictionary).keys():
			var v: Variant = (raw_pouch as Dictionary)[k]
			var eid: String = (
				str((v as Dictionary).get("item_id", (v as Dictionary).get("id", str(k))))
				if v is Dictionary
				else str(k)
			)
			if eid != "" and not out.has(eid):
				out.append(eid)
	var spb: Variant = npc.get("slotted_phu_bao", null)
	if spb is Dictionary:
		var pbid: String = str((spb as Dictionary).get("item_id", ""))
		if pbid != "" and not out.has(pbid):
			out.append(pbid)
	return out


## True iff [param item_id] is protected under `#30` Rule 9 on [param npc] (`c.equipped` OR `c.talisman_pouch` /
## `slotted_phu_bao`), barring it from NPC Barter offers, Direct Trade, and Auction consignment while keeping
## it lootable on death via `WorldDB.items_on_death()` (npc-builds.md Rule 10, AC-NB-19).
static func is_npc_protected_item(npc: Dictionary, item_id: String) -> bool:
	return (
		not npc.is_empty()
		and item_id != ""
		and (Array(npc.get("equipped", [])).has(item_id) or talisman_pouch_ids(npc).has(item_id))
	)


## True iff [param item] must be excluded from [param npc]'s Barter/Trade offers and Auction consignment lists
## (`#30` Rule 9 `equipped`/`talisman_pouch`, `#20` Rule 18 `shelf_protected`, bound/reserved/consigned/destroyed).
static func is_npc_offer_blocked(npc: Dictionary, item: Dictionary) -> bool:
	if item.is_empty() or _is_item_destroyed(item):
		return true
	var iid: String = str(item.get("id", ""))
	if iid == "" or is_npc_protected_item(npc, iid) or is_npc_trade_banned(item):
		return true
	if bool(item.get("bound", false)) or bool(item.get("reserved", false)) or bool(item.get("consigned", false)):
		return true
	if str(item.get("auction_id", "")) != "" or str(item.get("consigned_auction_id", "")) != "":
		return true
	if bool(item.get("is_phu_bao", false)) and int(item.get("charges", 0)) <= 0:
		return true
	return str(item.get("kind", "")) == "herb" and int(item.get("plot", -1)) >= 0


## Filters a Tier-2 Barter catalog `{offered, locked, ...}` so `0` `c.equipped`, `0` `c.talisman_pouch`,
## and `0` `shelf_protected: true` items ever appear (`#30` Rule 9, `#20` Rule 5, AC-NB-19).
static func filter_npc_barter_offer(npc: Dictionary, barter_offer: Dictionary) -> Dictionary:
	var out: Dictionary = barter_offer.duplicate()
	for k in ["offered", "locked"]:
		var clean: Array = []
		for entry in Array(barter_offer.get(k, [])):
			if not (entry is Dictionary):
				continue
			var ed: Dictionary = entry as Dictionary
			var eid: String = str(ed.get("id", ed.get("item_id", "")))
			var it: Dictionary = ed.get("item", {}) as Dictionary if ed.get("item", null) is Dictionary else {}
			if not is_npc_protected_item(npc, eid) and (it.is_empty() or not is_npc_trade_banned(it)):
				clean.append(ed)
		out[k] = clean
	return out


## Filters a Tier-1 Direct Trade catalog `{shown, locked, ...}` so `0` `c.equipped`, `0` `c.talisman_pouch`,
## and `0` `shelf_protected: true` items ever appear (`#30` Rule 9, `#20` Rule 5, AC-NB-19).
static func filter_npc_trade_offer(npc: Dictionary, trade_offer: Dictionary) -> Dictionary:
	var out: Dictionary = trade_offer.duplicate()
	var clean_shown: Array = []
	for raw_it in Array(trade_offer.get("shown", [])):
		if raw_it is Dictionary and not is_npc_offer_blocked(npc, raw_it as Dictionary):
			clean_shown.append(raw_it)
	var clean_locked: Array = []
	for raw_lk in Array(trade_offer.get("locked", [])):
		if (
			raw_lk is Dictionary
			and (raw_lk as Dictionary).get("item", null) is Dictionary
			and not is_npc_offer_blocked(npc, (raw_lk as Dictionary).get("item") as Dictionary)
		):
			clean_locked.append(raw_lk)
	out["shown"] = clean_shown
	out["locked"] = clean_locked
	return out


## Returns [param npc]'s unequipped surplus items eligible for Auction consignment, strictly excluding
## `c.equipped`, `c.talisman_pouch`, `c.natal_item_id`, `shelf_protected: true` Rule 18 par manuals,
## bound/reserved/consigned items, spent Phù Bảo, permanent `max_uses` pills, and sect-forbidden manuals
## (`#30` Rule 9, `#20` Rule 5, AC-NB-19).
static func npc_auction_consignment_candidates(gd: GameData, db: WorldDB, npc: Dictionary) -> Array:
	var out: Array = []
	if gd == null or db == null or npc.is_empty():
		return out
	var npc_id: String = str(npc.get("id", ""))
	if npc_id == "":
		return out
	var nat_id: String = str(npc.get("natal_item_id", npc.get("nurtured_id", "")))
	for it in db.items_of(npc_id):
		if is_npc_offer_blocked(npc, it):
			continue
		if (nat_id != "" and str(it.get("id", "")) == nat_id) or str(it.get("sect_owner_id", "")) != "":
			continue
		if MarketAppraisal.is_non_fungible(gd, it) and not MarketAppraisal.is_permanent_max_uses_pill(gd, it):
			out.append(it)
	return out


func _sect_blocks_player(sid: String, player_sect_id: String) -> bool:
	if sid == "":
		return false
	var sect: Dictionary = _db.get_record("sects", sid)
	if sect.is_empty():
		return false
	if str(sect.get("status", "active")) != "active":
		return true
	return int(sect.get("dials", {}).get("openness", 2)) <= 0 and (player_sect_id == "" or player_sect_id != sid)


## Evaluates public-market access at [param place_id] for a player in [param player_sect_id]
## ("" for loose cultivators; market.md Rules 3 & 5, AC-RE-24, AC-MK-08c).
## Returns `{ok, reason, message}` distinguishing `"no_market"`, `"market_closed"`, and `"market_embargoed"`.
## Public markets do NOT refuse negative sect standing (`st <= -30`); controlling-sect members still trade under Embargo.
func market_access_check(place_id: String, player_sect_id: String = "") -> Dictionary:
	var place: Dictionary = _db.get_record("places", place_id)
	if place.is_empty() or not bool(place.get("market", false)):
		return _fail("no_market", "There is no market here.")
	if (
		bool(place.get("destroyed", false))
		or (place.has("destroyed_year") and place.get("destroyed_year", null) != null)
	):
		return _fail("market_closed", "This market has been destroyed.")
	if bool(place.get("closed", false)):
		return _fail("market_closed", "This market is closed.")
	var check_sids: Array[String] = []
	var h_sid: String = str(place.get("holder", ""))
	var s_sid: String = str(place.get("sect_id", ""))
	if h_sid != "":
		check_sids.append(h_sid)
	if s_sid != "" and s_sid != h_sid:
		check_sids.append(s_sid)
	if _db.count(WorldEconomy.TABLE) > 0:
		var mid: String = WorldEconomy.market_of_region(_db, _db.get_record("regions", str(place.get("region_id", ""))))
		if mid != "":
			var m_sid: String = str(_db.get_record(WorldEconomy.TABLE, mid).get("sect_id", ""))
			if m_sid != "" and not check_sids.has(m_sid):
				check_sids.append(m_sid)
		elif str(place.get("kind", "")) == "great_seat" and check_sids.is_empty():
			return _fail("market_closed", "This market is closed.")
	for sid in check_sids:
		var sect: Dictionary = _db.get_record("sects", sid)
		if not sect.is_empty() and str(sect.get("status", "active")) != "active":
			return _fail("market_closed", "This market is closed.")
	for sid in check_sids:
		var sect: Dictionary = _db.get_record("sects", sid)
		if (
			not sect.is_empty()
			and int(sect.get("dials", {}).get("openness", 2)) <= 0
			and (player_sect_id == "" or player_sect_id != sid)
		):
			return _fail("market_embargoed", "This market is embargoed to outsiders.")
	return {"ok": true, "reason": "", "message": ""}


## True iff [param place_id] is an Open, non-destroyed, non-Embargoed market accessible to a player
## belonging to [param player_sect_id] ("" for loose cultivators; market.md Rules 3 & 5, AC-MK-06).
## Zero-allocation fast path for hot callers such as [method check_par_manuals_season].
func is_market_open_to_player(place_id: String, player_sect_id: String = "") -> bool:
	var place: Dictionary = _db.get_record("places", place_id)
	if place.is_empty() or not bool(place.get("market", false)) or bool(place.get("closed", false)):
		return false
	if (
		bool(place.get("destroyed", false))
		or (place.has("destroyed_year") and place.get("destroyed_year", null) != null)
	):
		return false
	var h_sid: String = str(place.get("holder", ""))
	if _sect_blocks_player(h_sid, player_sect_id):
		return false
	var s_sid: String = str(place.get("sect_id", ""))
	if s_sid != h_sid and _sect_blocks_player(s_sid, player_sect_id):
		return false
	if _db.count(WorldEconomy.TABLE) > 0:
		var mid: String = WorldEconomy.market_of_region(_db, _db.get_record("regions", str(place.get("region_id", ""))))
		if mid != "":
			var m_sid: String = str(_db.get_record(WorldEconomy.TABLE, mid).get("sect_id", ""))
			if m_sid != h_sid and m_sid != s_sid and _sect_blocks_player(m_sid, player_sect_id):
				return false
		elif str(place.get("kind", "")) == "great_seat" and h_sid == "" and s_sid == "":
			return false
	return true


static func _is_better_fallback(
	pid: String, rank: int, pw: float, best_id: String, best_rank: int, best_w: float
) -> bool:
	if best_id == "" or rank > best_rank:
		return true
	return rank == best_rank and (pw > best_w + 1e-9 or (absf(pw - best_w) <= 1e-9 and pid < best_id))


func _place_par_manual(par: int, element: String, key: String, dest_id: String) -> Dictionary:
	var m: Dictionary = _par_manual(par, element)
	if m.is_empty():
		return {}
	m["shelf_protected"] = true
	m["reserved"] = false
	m["par_key"] = key
	m["owner_id"] = owner_of(dest_id)
	var mid: String = _db.add("items", m)
	return {"id": mid, "item": m}


## Rule 18 (cong-phap.md Rule 18, market.md Rule 5, AC-MK-06): deterministically places all 15
## par-tier single-element main cultivation manuals (CF/NS/DT × 5 elements) at matching-element
## Open `great_seat`s (lexicographic Open fallback, or [param fallback_place_id] off-continent)
## with `shelf_protected: true` and `reserved: false`, tracked in `w_meta["par_manual_ids"]`
## (or `w_par_manuals` when no `w_meta` exists off-continent). Idempotent: never duplicates any
## non-destroyed manual still present in `WorldDB`. Returns the `par_manual_ids` dictionary.
func stock_guaranteed(fallback_place_id: String = "") -> Dictionary:
	var par_ids: Dictionary = _get_par_manual_ids()
	var missing: Array = []
	var el_cycle: Array = _gd.element_cycle()
	for r in range(2, _gd.realms().size()):
		var par: int = CongPhap.par_tier(_gd, r)
		for e_v in el_cycle:
			var e: String = str(e_v)
			var key: String = "%d:%s" % [r, e]
			if par_ids.has(key):
				var ex: Dictionary = _db.get_record("items", str(par_ids[key]))
				if not ex.is_empty() and not _is_item_destroyed(ex):
					continue
			missing.append([r, par, e, key])
	if missing.is_empty():
		_save_par_manual_ids(par_ids)
		return par_ids

	var has_great_seats: bool = false
	var primary_by_el: Dictionary = {}
	var secondary_by_el: Dictionary = {}
	var w_map: Dictionary = _gd.file(WorldEconomy.FILE).get("shop", {}).get("w_place", {})
	var best_id: String = ""
	var best_rank: int = -1
	var best_w: float = -1.0
	for p in _db.all("places"):
		var pkind: String = str(p.get("kind", ""))
		if not has_great_seats and pkind == "great_seat" and bool(p.get("market", false)):
			has_great_seats = true
		var pid: String = str(p.get("id", ""))
		if not is_market_open_to_player(pid, ""):
			continue
		if pkind == "great_seat":
			var sid: String = str(p.get("sect_id", p.get("holder", "")))
			var els: Array = _sect_element_list(_db.get_record("sects", sid) if sid != "" else {})
			if not els.is_empty():
				var e0: String = str(els[0])
				if not primary_by_el.has(e0):
					primary_by_el[e0] = []
				(primary_by_el[e0] as Array).append(pid)
				for ei in range(1, els.size()):
					var ek: String = str(els[ei])
					if not secondary_by_el.has(ek):
						secondary_by_el[ek] = []
					(secondary_by_el[ek] as Array).append(pid)
		var rank: int = 2 if pkind == "great_seat" else (1 if pkind == "city" else 0)
		var pw: float = float(w_map.get(pkind, 1.0))
		if _is_better_fallback(pid, rank, pw, best_id, best_rank, best_w):
			best_id = pid
			best_rank = rank
			best_w = pw

	var seat_by_el: Dictionary = {}
	for e_v in el_cycle:
		var e: String = str(e_v)
		var hits: Variant = primary_by_el.get(e)
		if not (hits is Array and not (hits as Array).is_empty()):
			hits = secondary_by_el.get(e)
		if hits is Array and not (hits as Array).is_empty():
			(hits as Array).sort()
			seat_by_el[e] = str((hits as Array)[0])
		else:
			seat_by_el[e] = best_id
	var fallback_open: bool = fallback_place_id != "" and is_market_open_to_player(fallback_place_id, "")

	for spec in missing:
		var chosen_seat: String = str(seat_by_el.get(str(spec[2]), best_id))
		var dest_id: String = chosen_seat if has_great_seats else ""
		if dest_id == "" and fallback_open:
			dest_id = fallback_place_id
		if dest_id == "":
			dest_id = chosen_seat
		if dest_id == "":
			continue
		var placed: Dictionary = _place_par_manual(int(spec[1]), str(spec[2]), str(spec[3]), dest_id)
		if not placed.is_empty():
			par_ids[str(spec[3])] = str(placed.id)
	_save_par_manual_ids(par_ids)
	return par_ids


## Seasonal O(15) Rule 18 par-manual integrity & relocation pass (market.md Rule 5, AC-MK-06).
## Runs at season start (`GameSession._pass_season()` after `_check_secret_realm_transitions()`):
## 1. If a tracked manual is missing or carries `destroyed_year`, spawns one replacement copy at an
##    Open matching-element seat (or nearest Open market) — never duplicating non-destroyed copies
##    (including Lost copies after heirless death).
## 2. If an unbought `shelf_protected: true` copy sits in a destroyed, `Closed`, or `Embargoed` seat,
##    relocates it via `db.set_owner()` to the nearest Open market (preferring [param start_region_id])
##    and appends a non-blocking News chronicle line naming the manual and destination market.
## Returns the array of newly logged News event IDs.
func check_par_manuals_season(
	year: int, season: int, player_sect_id: String = "", start_region_id: String = ""
) -> Array:
	var news: Array = []
	var par_ids_live: Dictionary = _peek_par_manual_ids()
	if par_ids_live.is_empty():
		return news
	var par_ids: Dictionary = par_ids_live
	var changed: bool = false
	for key_v in par_ids_live.keys():
		var key: String = str(key_v)
		var iid: String = str(par_ids_live[key_v])
		var item: Dictionary = _db.get_record("items", iid) if iid != "" else {}
		if item.is_empty() or _is_item_destroyed(item):
			var parts: PackedStringArray = key.split(":")
			if parts.size() != 2:
				continue
			var dest_id: String = _choose_par_seat(parts[1], player_sect_id)
			if dest_id == "":
				dest_id = _find_relocation_market({}, start_region_id, player_sect_id)
			if dest_id == "":
				continue
			var placed: Dictionary = _place_par_manual(CongPhap.par_tier(_gd, int(parts[0])), parts[1], key, dest_id)
			if placed.is_empty():
				continue
			if not changed:
				par_ids = par_ids_live.duplicate()
				changed = true
			par_ids[key] = str(placed.id)
			news.append(
				_log_par_news(
					year,
					season,
					"par_manual_restocked",
					str((placed.item as Dictionary).get("name", key)),
					dest_id,
					str(_db.get_record("places", dest_id).get("name", dest_id)),
					str(placed.id)
				)
			)
			continue
		if not bool(item.get("shelf_protected", false)):
			continue
		var cur_owner: String = str(item.get("owner_id", ""))
		if not cur_owner.begins_with("market:"):
			continue
		var cur_pid: String = cur_owner.substr(7)
		if is_market_open_to_player(cur_pid, player_sect_id):
			continue
		var dest_id: String = _find_relocation_market(
			_db.get_record("places", cur_pid), start_region_id, player_sect_id, cur_pid
		)
		if dest_id == "" or dest_id == cur_pid:
			continue
		_db.set_owner(item, owner_of(dest_id))
		news.append(
			_log_par_news(
				year,
				season,
				"par_manual_relocated",
				str(item.get("name", key)),
				dest_id,
				str(_db.get_record("places", dest_id).get("name", dest_id)),
				iid,
				cur_pid
			)
		)
	if changed:
		_save_par_manual_ids(par_ids)
	return news


func _peek_par_manual_ids() -> Dictionary:
	for wid in ["w_meta", "w_par_manuals"]:
		if _db.has_record("world", wid):
			var raw: Variant = _db.get_record("world", wid).get("par_manual_ids", null)
			return raw as Dictionary if raw is Dictionary else {}
	return {}


func _get_par_manual_ids() -> Dictionary:
	return _peek_par_manual_ids().duplicate()


func _save_par_manual_ids(par_ids: Dictionary) -> void:
	if _db.has_record("world", "w_meta"):
		_db.get_record("world", "w_meta")["par_manual_ids"] = par_ids.duplicate()
	else:
		_db.put("world", {"id": "w_par_manuals", "par_manual_ids": par_ids.duplicate()})


static func _is_item_destroyed(item: Dictionary) -> bool:
	if item.is_empty():
		return true
	var dy: Variant = item.get("destroyed_year", null)
	return dy != null and int(dy) >= 0


## Returns the canonical element and accepted-variant IDs stocked on a sect seat's manual shelf
## (`great_seat` / `sect_hall`): lineage/lean elements followed by `accepted_variants` (deduplicated).
func sect_seat_manual_elements(sect: Dictionary) -> Array:
	if sect.is_empty():
		return []
	var out: Array = _sect_element_list(sect)
	for av in SectAdmission.accepted_variants_of(_gd, sect):
		var avs: String = str(av)
		if avs != "" and not out.has(avs):
			out.append(avs)
	return out


func _sect_element_list(sect: Dictionary) -> Array:
	var out: Array = []
	for k in ["leans", "elements", "lineage_elements"]:
		var arr_v: Variant = sect.get(k, null)
		if arr_v is Array:
			for e in arr_v as Array:
				var es: String = str(e)
				if es != "" and not out.has(es):
					out.append(es)
	return out


func _choose_par_seat(element: String, player_sect_id: String = "") -> String:
	var primary_hits: Array[String] = []
	var secondary_hits: Array[String] = []
	var w_map: Dictionary = _gd.file(WorldEconomy.FILE).get("shop", {}).get("w_place", {})
	var best_id: String = ""
	var best_rank: int = -1
	var best_w: float = -1.0
	for p in _db.all("places"):
		var pid: String = str(p.get("id", ""))
		if not is_market_open_to_player(pid, player_sect_id):
			continue
		var pkind: String = str(p.get("kind", ""))
		if pkind == "great_seat":
			var sid: String = str(p.get("sect_id", p.get("holder", "")))
			var els: Array = _sect_element_list(_db.get_record("sects", sid) if sid != "" else {})
			if not els.is_empty() and str(els[0]) == element:
				primary_hits.append(pid)
			elif els.has(element):
				secondary_hits.append(pid)
		var rank: int = 2 if pkind == "great_seat" else (1 if pkind == "city" else 0)
		var pw: float = float(w_map.get(pkind, 1.0))
		if _is_better_fallback(pid, rank, pw, best_id, best_rank, best_w):
			best_id = pid
			best_rank = rank
			best_w = pw
	if not primary_hits.is_empty():
		primary_hits.sort()
		return primary_hits[0]
	if not secondary_hits.is_empty():
		secondary_hits.sort()
		return secondary_hits[0]
	return best_id


static func _is_better_reloc(
	pid: String, dist_sq: float, pw: float, best_id: String, best_dist: float, best_w: float
) -> bool:
	if best_id == "" or dist_sq < best_dist - 1e-9:
		return true
	return (
		((is_inf(dist_sq) and is_inf(best_dist)) or absf(dist_sq - best_dist) <= 1e-9)
		and (pw > best_w + 1e-9 or (absf(pw - best_w) <= 1e-9 and pid < best_id))
	)


func _find_relocation_market(
	from_place: Dictionary, start_region_id: String, player_sect_id: String, exclude_place_id: String = ""
) -> String:
	var w_map: Dictionary = _gd.file(WorldEconomy.FILE).get("shop", {}).get("w_place", {})
	var has_origin: bool = false
	var ox: float = 0.0
	var oy: float = 0.0
	var ft_v: Variant = from_place.get("tile", null)
	if not (ft_v is Array and (ft_v as Array).size() >= 2) and start_region_id != "":
		ft_v = _db.get_record("regions", start_region_id).get("centre_tile", null)
	if ft_v is Array and (ft_v as Array).size() >= 2:
		ox = float((ft_v as Array)[0])
		oy = float((ft_v as Array)[1])
		has_origin = true
	var best_prov_id: String = ""
	var best_prov_dist: float = INF
	var best_prov_w: float = -1.0
	var best_any_id: String = ""
	var best_any_dist: float = INF
	var best_any_w: float = -1.0
	for p in _db.all("places"):
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == exclude_place_id or not is_market_open_to_player(pid, player_sect_id):
			continue
		var pw: float = float(w_map.get(str(p.get("kind", "")), 1.0))
		var dist_sq: float = _tile_dist_sq(p.get("tile", null), ox, oy) if has_origin else INF
		if (
			start_region_id != ""
			and str(p.get("region_id", "")) == start_region_id
			and _is_better_reloc(pid, dist_sq, pw, best_prov_id, best_prov_dist, best_prov_w)
		):
			best_prov_id = pid
			best_prov_dist = dist_sq
			best_prov_w = pw
		if _is_better_reloc(pid, dist_sq, pw, best_any_id, best_any_dist, best_any_w):
			best_any_id = pid
			best_any_dist = dist_sq
			best_any_w = pw
	return best_prov_id if best_prov_id != "" else best_any_id


func _log_par_news(
	year: int,
	season: int,
	kind: String,
	manual_name: String,
	dest_place_id: String,
	dest_place_name: String,
	item_id: String,
	from_place_id: String = ""
) -> String:
	var text: String = (
		(
			"A replacement copy of %s has appeared at the open market at %s."
			if kind == "par_manual_restocked"
			else "The par manual %s has been moved to the open market at %s."
		)
		% [manual_name, dest_place_name]
	)
	return (
		_db
		. add(
			"events",
			{
				"year": year,
				"season": season,
				"kind": kind,
				"news": true,
				"place": dest_place_id,
				"from_place": from_place_id,
				"item": item_id,
				"text": text,
				"text_key": "news." + kind,
				"text_params": {"manual": manual_name, "place": dest_place_name},
			}
		)
	)


func _par_manual(par: int, element: String) -> Dictionary:
	for t in _gd.cong_phap_file().get("templates", []):
		if int(t.tier) == par and t.tech_kind == "main" and t.names == [element]:
			return _items.manual_from_template(t)
	var r := RandomNumberGenerator.new()
	r.seed = RngUtils.stable_hash("%d:%s" % [par, element])
	var m: Dictionary = _items.cong_phap(r, par, [element])
	m["tech_id"] = "par_%d_%s" % [par, element]
	return m


## Items for sale at a place.
func stock(place_id: String) -> Array:
	return _db.items_of(owner_of(place_id))


## True iff [param item] is the fixed-price `linh_thach_khoang` spirit-stone ore (AC-TG-01b: 9 buy / 7 sell everywhere,
## immune to class, scarcity, charm, standing, F1 modifiers, and `#30` haggle).
static func is_linh_thach_khoang(item: Dictionary) -> bool:
	return str(item.get("kind", "")) == "material" and str(item.get("template", "")) == "linh_thach_khoang"


## True iff [param item] is a sect-forbidden `chân truyền` manual (`sect_owner_id != ""`) whose owner sect
## controls [param place_id]'s settlement, region, or regional market (sects.md Rule 23a, market.md Rule 3).
func is_forbidden_manual_here(item: Dictionary, place_id: String) -> bool:
	var owner_sect: String = str(item.get("sect_owner_id", ""))
	if owner_sect == "":
		return false
	var place: Dictionary = _db.get_record("places", place_id)
	if place.is_empty():
		return false
	if str(place.get("holder", "")) == owner_sect or str(place.get("sect_id", "")) == owner_sect:
		return true
	var reg: Dictionary = _db.get_record("regions", str(place.get("region_id", "")))
	if not reg.is_empty() and str(reg.get("holder", "")) == owner_sect:
		return true
	if _db.count(WorldEconomy.TABLE) > 0:
		var mid: String = WorldEconomy.market_of_region(_db, reg)
		if mid != "" and str(_db.get_record(WorldEconomy.TABLE, mid).get("sect_id", "")) == owner_sect:
			return true
	return false


## True iff [param item_id] is [param c]'s attuned Natal Treasure (`c.natal_item_id`, fallback `c.nurtured_id`; market.md Rule 7).
static func is_natal_item(c: Character, item_id: String) -> bool:
	if c == null or item_id == "":
		return false
	return (c.natal_item_id == item_id) if c.natal_item_id != "" else (c.nurtured_id != "" and c.nurtured_id == item_id)


## Clears [param c]'s Natal Treasure bond voluntarily (0 heart-demon penalty) when [param item_id] leaves ownership
## via a confirmed sale, pawn, barter, or consignment (market.md Rule 7, AC-MK-08a).
func clear_natal_on_voluntary_outbound(c: Character, item_id: String) -> Dictionary:
	if not is_natal_item(c, item_id):
		return {"broken": false, "previous_item_id": "", "previous_seasons": 0, "heart_demon_added": 0.0}
	if c.natal_item_id == "" and c.nurtured_id == item_id:
		c.natal_item_id = item_id
	return Refinery.handle_natal_item_removed(_gd, c, item_id, false)


## Uniform Rule 7 outbound refusal guard across ALL Tier-1 and Tier-2 channels (`sell`, `sell_bulk`,
## `sell_phu_bao_collector`, `pawn`, `barter`, `consign`, and `#30` `_exec_trade`; market.md Rule 7, AC-MK-08a).
## When [param require_market] is true, also enforces `place.market`, Embargo/Closed access, and owner-sect
## forbidden manual territory refusal. Returns `{ok, reason, code, message, item, is_natal, natal_seasons}`.
func validate_outbound_item(c: Character, place_id: String, item_id: String, require_market: bool = true) -> Dictionary:
	if require_market:
		var acc: Dictionary = market_access_check(place_id, c.sect_id)
		if not bool(acc.ok):
			return _fail_code(str(acc.reason), str(acc.message), {"item": {}})
	if _db.has_record("people", item_id) and bool(_db.get_record("people", item_id).get("is_beast", false)):
		return _fail_code("living_companion", "Living spirit beasts cannot be traded at markets.", {"item": {}})
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty():
		for col in c.insect_colonies:
			if col is Dictionary and str((col as Dictionary).get("id", "")) == item_id:
				return _fail_code(
					"living_companion", "Living spirit insect colonies cannot be traded at markets.", {"item": {}}
				)
		return _fail_code("not_owned", "You do not own %s." % item_id, {"item": {}})
	var ikind: String = str(item.get("kind", ""))
	if bool(item.get("is_beast", false)) or ikind in ["spirit_beast", "beast", "insect_colony", "colony"]:
		return _fail_code("living_companion", "Living companions cannot be traded at markets.", {"item": item})
	if bool(item.get("consigned", false)) or str(item.get("owner_id", "")).begins_with("auction:"):
		return _fail_code(
			"consigned_item", "Consigned to an upcoming Auction — cancel consignment first.", {"item": item}
		)
	if str(item.get("owner_id", "")) != c.id:
		return _fail_code("not_owned", "You do not own %s." % item_id, {"item": item})
	var iname: String = str(item.get("name", item_id))
	if c.equipped.has(item_id):
		return _fail_code("equipped_item", "Unequip %s first." % iname, {"item": item})
	if not c.is_player:
		if is_npc_trade_banned(item):
			return _fail_code(
				"npc_trade_banned", "NPCs cannot trade shelf-protected Rule 18 par manuals.", {"item": item}
			)
		if is_npc_protected_item(_db.get_record("people", c.id), item_id):
			return _fail_code(
				"npc_equipped_item",
				"NPCs will not trade equipped or talisman-pouch items (#30 Rule 9).",
				{"item": item}
			)
	if ikind == "herb" and int(item.get("plot", -1)) >= 0:
		return _fail_code("planted_herb", "Harvest %s before selling it." % iname, {"item": item})
	if bool(item.get("bound", false)):
		return _fail_code(
			"bound_item", "Bound — cannot be sold or traded; use Discard in Inventory to remove.", {"item": item}
		)
	if bool(item.get("reserved", false)):
		return _fail_code("reserved_item", "Reserved for active crafting — cancel the job first.", {"item": item})
	if bool(item.get("is_phu_bao", false)) and int(item.get("charges", 0)) <= 0:
		return _fail_code("spent_phu_bao", "Spent Phù Bảo has no remaining charges to sell.", {"item": item})
	if require_market and is_forbidden_manual_here(item, place_id):
		return _fail_code(
			"forbidden_sect_manual", "Forbidden sect manual — traders here refuse to touch it.", {"item": item}
		)
	var is_nat: bool = is_natal_item(c, item_id)
	return {
		"ok": true,
		"reason": "",
		"code": "",
		"message": "",
		"item": item,
		"is_natal": is_nat,
		"natal_seasons": c.natal_seasons if is_nat else 0
	}


## Validates an outbound item for NPC interaction channels (`gift`, `trade_curio`, `person_verbs` previews),
## combining [method validate_outbound_item] (`require_market = false`) with destroyed, shelf-protected,
## quest-token, and slotted-Phù-Bảo guards.
func validate_npc_outbound(c: Character, place_id: String, item_id: String) -> Dictionary:
	var vchk: Dictionary = validate_outbound_item(c, place_id, item_id, false)
	if not bool(vchk.ok):
		return vchk
	var it: Dictionary = vchk.item
	if it.get("destroyed_year", null) != null:
		return _fail_code("not_owned", "That item is no longer available.", {"item": it})
	if is_npc_trade_banned(it):
		return _fail_code(
			"npc_trade_banned", "Shelf-protected Rule 18 par manuals cannot be given or traded to NPCs.", {"item": it}
		)
	if bool(it.get("quest_token", false)) or bool(it.get("is_quest_item", false)) or str(it.get("quest_id", "")) != "":
		return _fail_code("quest_token", "Quest tokens cannot be given or traded to NPCs.", {"item": it})
	if c != null and str(c.slotted_phu_bao.get("item_id", "")) == item_id:
		return _fail_code("slotted_phu_bao", "Unequip slotted Phù Bảo before giving or trading it.", {"item": it})
	return vchk


func _mi_luc_of(c: Character, sheet: StatSheet) -> float:
	if sheet != null:
		return sheet.effective("mi_luc", c)
	return float(c.base_stat("mi_luc")) if c != null else 50.0


func _standing_for(c: Character, place: Dictionary, ctx: Dictionary) -> float:
	if c == null or ctx.is_empty():
		return 0.0
	var cands: Array[String] = [
		str(place.get("holder", "")),
		str(place.get("sect_id", "")),
		str(_db.get_record(WorldEconomy.TABLE, str(ctx.get("market", ""))).get("sect_id", ""))
	]
	for cand in cands:
		if cand != "":
			var srec: Dictionary = _db.get_record("sects", cand)
			if not srec.is_empty() and str(srec.get("status", "active")) == "active":
				return clampf(SectMembers.new(_gd, _db).standing(cand, c.id), -100.0, 100.0)
	return 0.0


## The class an item trades in (Regional Economy & Trade rule 4, Trade Goods rule 8a): a herb or material is a raw good
## of its kind and rarity band ([method WorldEconomy.class_of]); `linh_thach_khoang` has no class (AC-TG-01b);
## pills, talismans, and artifacts resolve their crafted class via [CraftEconomy]. `{raw, k, good}`.
func item_class(item: Dictionary) -> Dictionary:
	if is_linh_thach_khoang(item):
		return {"raw": false, "k": "", "good": "", "fixed_khoang": true}
	match str(item.get("kind", "")):
		"herb", "material":
			var t: String = str(item.get("template", ""))
			return {"raw": true, "k": WorldEconomy.class_of(_gd, t), "good": t}
		"pill", "talisman", "artifact":
			var cc: String = CraftEconomy.class_of_item(_gd, item, float(_items.value_of(item)))
			if cc != "":
				return {"raw": false, "k": cc, "good": ""}
	return {"raw": false, "k": "", "good": ""}


func _place_for(item: Dictionary, place_id: String) -> Dictionary:
	var owner: String = str(item.get("owner_id", ""))
	return _db.get_record("places", owner.substr(7) if owner.begins_with("market:") else place_id)


func _resolve_place(c: Character, item: Dictionary, place_id: String) -> Dictionary:
	return _place_for(item, place_id if place_id != "" else (c.location_id if c != null else ""))


func _shop_ctx(item: Dictionary, place: Dictionary) -> Dictionary:
	if place.is_empty() or _db.count(WorldEconomy.TABLE) == 0:
		return {}
	var region: Dictionary = _db.get_record("regions", str(place.get("region_id", "")))
	var mid: String = WorldEconomy.market_of_region(_db, region)
	if mid == "":
		return {}
	var ic: Dictionary = item_class(item)
	var p_loc: float = (
		WorldEconomy.local_price(_db, str(region.id), str(ic.k)) if (bool(ic.raw) or str(ic.k) != "") else 1.0
	)
	var sf: float = WorldEconomy.scarcity_factor(_gd, _db, mid, str(ic.good)) if bool(ic.raw) else 1.0
	return {
		"raw": bool(ic.raw),
		"k": str(ic.k),
		"good": str(ic.good),
		"p_loc": p_loc,
		"sf": sf,
		"kind": str(place.get("kind", "")),
		"market": mid,
		"region": str(region.id),
		"place": str(place.id)
	}


func _has_slip_class(ctx: Dictionary) -> bool:
	var k: String = str(ctx.get("k", ""))
	if k == "":
		return false
	if bool(ctx.get("raw", false)):
		return true
	var crafted: Variant = _db.get_record(WorldEconomy.TABLE, str(ctx.get("market", ""))).get("crafted", null)
	return crafted is Dictionary and (crafted as Dictionary).has(k)


func _vip_dp(c: Character, place: Dictionary, ctx: Dictionary) -> float:
	var vip: Dictionary = GreatProjects.market_vip_terms(_gd, _db, c, place)
	return _place_demand(ctx) * (float(vip.dp_mult) if bool(vip.active) else 1.0)


func _slip_for(
	cfg: Dictionary, c: Character, place: Dictionary, ctx: Dictionary, v: float, q_override: float = -1.0
) -> float:
	if not _has_slip_class(ctx):
		return 1.0
	var q_use: float = q_override if q_override >= 0.0 else _sold_here(ctx)
	return EconomyRules.slip(cfg, WorldEconomy.kind_of_class(str(ctx.k)), q_use, v, _vip_dp(c, place, ctx))


func _breakdown_loc_sf(b: Breakdown, ctx: Dictionary) -> void:
	if absf(float(ctx.p_loc) - 1.0) > 1e-9:
		b.mul("Local price", float(ctx.p_loc))
	if absf(float(ctx.sf) - 1.0) > 1e-9:
		b.mul("Scarcity", float(ctx.sf))


## Price to buy one unit (Formula G + Market F1). On-continent raw goods ignore charm/standing/F1;
## `linh_thach_khoang` stays fixed 9 everywhere; Tier-1 finished goods apply clamped charm, live sect standing,
## and `#40` `buy_price_pct` bounded by `f_buy_floor = 0.56` (`min_buy = 0.84x`).
func buy_price(c: Character, sheet: StatSheet, item: Dictionary, place_id: String = "") -> int:
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	if is_linh_thach_khoang(item):
		return int(cfg.shop.get("linh_thach_khoang_buy", 9))
	var place: Dictionary = _resolve_place(c, item, place_id)
	var ctx := _shop_ctx(item, place)
	var v: float = float(_items.value_of(item))
	var mi: float = _mi_luc_of(c, sheet)
	var b_pct: float = sheet.total("buy_price_pct") if sheet != null else 0.0
	var vip: Dictionary = GreatProjects.market_vip_terms(_gd, _db, c, place)
	var bm_ov: float = float(vip.bm_eff) if bool(vip.active) else -1.0
	if not ctx.is_empty():
		return EconomyRules.buy_price(
			cfg,
			v,
			float(ctx.p_loc),
			bool(ctx.raw),
			str(ctx.kind),
			mi,
			0.0 if bool(ctx.raw) else _standing_for(c, place, ctx),
			float(ctx.sf),
			b_pct,
			bm_ov
		)
	return EconomyRules.buy_price(cfg, v, 1.0, false, "", mi, 0.0, 1.0, b_pct, bm_ov)


## Structured [Breakdown] for buying one unit of [param item] at [param place_id] (ADR-0013, market.md F1).
func buy_price_breakdown(c: Character, sheet: StatSheet, item: Dictionary, place_id: String = "") -> Breakdown:
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var sh: Dictionary = cfg.shop
	var b := Breakdown.new("Buy price")
	if is_linh_thach_khoang(item):
		b.base("Linh Thạch Khoáng (fixed)", float(int(sh.get("linh_thach_khoang_buy", 9))))
		return b
	var place: Dictionary = _resolve_place(c, item, place_id)
	var ctx := _shop_ctx(item, place)
	b.base("Base value", float(_items.value_of(item)))
	var on_cont: bool = not ctx.is_empty()
	if on_cont:
		_breakdown_loc_sf(b, ctx)
	if on_cont and bool(ctx.raw):
		b.mul("Raw bulk spread", float(sh.bm_raw))
	else:
		var pre_markup: float = b.total
		var vip: Dictionary = GreatProjects.market_vip_terms(_gd, _db, c, place)
		var bm_base_f: float = float(sh.bm_fin)
		b.mul(
			"%s buy markup" % str(vip.label) if bool(vip.active) else "Retail buy markup",
			float(vip.bm_eff) if bool(vip.active) else bm_base_f
		)
		var ch: float = EconomyRules.charm_offset(cfg, _mi_luc_of(c, sheet))
		if absf(ch) > 1e-9:
			b.mul("Presence (Mị lực)", 1.0 - ch)
		var stp: float = (
			1.0
			- (
				float(sh.get("st_buy_step", 0.002))
				* clampf(_standing_for(c, place, ctx) if on_cont else 0.0, -100.0, 100.0)
			)
		)
		if absf(stp - 1.0) > 1e-9:
			b.mul("Sect standing", stp)
		var mb: float = EconomyRules.m_buy_factor(cfg, sheet.total("buy_price_pct") if sheet != null else 0.0)
		if absf(mb - 1.0) > 1e-9:
			b.mul("Buy price modifier", mb)
		b.clamp_to(
			pre_markup * bm_base_f * float(sh.get("f_buy_floor", 0.56)),
			INF,
			"Floored at 0.84× min retail ratio",
			"floor"
		)
	if on_cont:
		var mg: float = float(sh.mg_buy.get(str(ctx.kind), 1.0))
		if absf(mg - 1.0) > 1e-9:
			b.mul("Settlement margin", mg)
	var final_p: int = maxi(1, ceili(b.total - 1e-6))
	if absf(float(final_p) - b.total) > 1e-9:
		b.add("Rounding (ceil)", float(final_p) - b.total)
	return b


## Price received for selling one unit at [param place_id] (Formula G + Market F1 with raw & crafted-class slippage,
## missing crafted-class guard for `"artifact1"`, live standing, and `f_sell_ceil = 1.32`).
func sell_price(c: Character, sheet: StatSheet, item: Dictionary, place_id: String = "") -> int:
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	if is_linh_thach_khoang(item):
		return int(cfg.shop.get("linh_thach_khoang_sell", 7))
	var place: Dictionary = _resolve_place(c, item, place_id)
	var ctx := _shop_ctx(item, place)
	var v: float = float(_items.value_of(item))
	var mi: float = _mi_luc_of(c, sheet)
	var s_pct: float = sheet.total("sell_price_pct") if sheet != null else 0.0
	if not ctx.is_empty():
		var sl: float = _slip_for(cfg, c, place, ctx, v)
		var st: float = 0.0 if bool(ctx.raw) else _standing_for(c, place, ctx)
		return EconomyRules.sell_price(
			cfg, v, float(ctx.p_loc), bool(ctx.raw), str(ctx.kind), mi, st, float(ctx.sf), _tar_in(item, ctx), sl, s_pct
		)
	return EconomyRules.sell_price(cfg, v, 1.0, false, "", mi, 0.0, 1.0, 0.0, 1.0, s_pct)


## Structured [Breakdown] for selling one unit of [param item] at [param place_id] (ADR-0013, market.md F1).
## Appends `"Capped at 0.792× max retail ratio"` whenever `f_sell_ceil` (`1.32`) binds.
func sell_price_breakdown(
	c: Character, sheet: StatSheet, item: Dictionary, place_id: String = "", q_sold_override: float = -1.0
) -> Breakdown:
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var sh: Dictionary = cfg.shop
	var b := Breakdown.new("Sell price")
	if is_linh_thach_khoang(item):
		b.base("Linh Thạch Khoáng (fixed)", float(int(sh.get("linh_thach_khoang_sell", 7))))
		return b
	var place: Dictionary = _resolve_place(c, item, place_id)
	var ctx := _shop_ctx(item, place)
	var v: float = float(_items.value_of(item))
	b.base("Base value", v)
	var on_cont: bool = not ctx.is_empty()
	if on_cont:
		_breakdown_loc_sf(b, ctx)
	if on_cont and bool(ctx.raw):
		b.mul("Raw bulk spread", float(sh.sr_raw))
	else:
		b.mul("Retail sell ratio", float(sh.sr_fin))
		var pre_mod: float = b.total
		var ch: float = EconomyRules.charm_offset(cfg, _mi_luc_of(c, sheet))
		if absf(ch) > 1e-9:
			b.mul("Presence (Mị lực)", 1.0 + ch)
		var sts: float = (
			1.0
			+ (
				float(sh.get("st_sell_step", 0.001))
				* clampf(_standing_for(c, place, ctx) if on_cont else 0.0, -100.0, 100.0)
			)
		)
		if absf(sts - 1.0) > 1e-9:
			b.mul("Sect standing", sts)
		var ms: float = EconomyRules.m_sell_factor(cfg, sheet.total("sell_price_pct") if sheet != null else 0.0)
		if absf(ms - 1.0) > 1e-9:
			b.mul("Sell price modifier", ms)
		var f_ceil: float = float(sh.get("f_sell_ceil", 1.32))
		var cap_target: float = pre_mod * f_ceil
		var steps_before: int = b.steps.size()
		b.clamp_to(-INF, cap_target, "Capped at 0.792× max retail ratio", "ceil")
		if (1.0 + ch) * sts * ms > f_ceil + 1e-6 and b.steps.size() == steps_before:
			b.total = cap_target
			b.steps.append(
				{
					"label": "Capped at 0.792× max retail ratio",
					"op": "clamp",
					"value": cap_target,
					"after": cap_target,
					"lo": -INF,
					"hi": cap_target,
					"bound_kind": "ceil",
					"clamped_side": "ceil"
				}
			)
	if on_cont:
		var mg: float = float(sh.mg_sell.get(str(ctx.kind), 1.0))
		if absf(mg - 1.0) > 1e-9:
			b.mul("Settlement margin", mg)
		var tar: float = _tar_in(item, ctx)
		if tar > 1e-9:
			b.mul("Import tariff", 1.0 - tar)
		var sl: float = _slip_for(cfg, c, place, ctx, v, q_sold_override)
		if sl < 1.0 - 1e-9:
			b.mul("Market slippage", sl)
	var final_p: int = maxi(1, floori(b.total + 1e-6))
	if absf(float(final_p) - b.total) > 1e-9:
		b.add("Rounding (floor)", float(final_p) - b.total)
	return b


## Computes `#30` Direct Trade buy/sell prices for [param item] at [param place_id], exempting on-continent raw goods
## (`ctx.raw == true`) and `linh_thach_khoang` from `haggle_prices`, and clamping Tier-1 finished goods strictly inside
## F1 universal bounds `[0.84x, 0.792x]` (market.md Rule 6, Formula F1, AC-MK-07b).
func npc_trade_prices(c: Character, sheet: StatSheet, item: Dictionary, place_id: String, haggled: bool) -> Dictionary:
	var base_b: int = buy_price(c, sheet, item, place_id)
	var base_s: int = sell_price(c, sheet, item, place_id)
	if is_linh_thach_khoang(item):
		return {"buy": base_b, "sell": base_s, "exempt": true, "buy_floor": base_b, "sell_ceil": base_s}
	var place: Dictionary = _resolve_place(c, item, place_id)
	var ctx := _shop_ctx(item, place)
	if not ctx.is_empty() and bool(ctx.raw):
		return {"buy": base_b, "sell": base_s, "exempt": true, "buy_floor": base_b, "sell_ceil": base_s}
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var v: float = float(_items.value_of(item))
	var p_loc: float = float(ctx.p_loc) if not ctx.is_empty() else 1.0
	var sf: float = float(ctx.sf) if not ctx.is_empty() else 1.0
	var pkind: String = str(ctx.kind) if not ctx.is_empty() else ""
	var tar: float = _tar_in(item, ctx) if not ctx.is_empty() else 0.0
	var sl: float = _slip_for(cfg, c, place, ctx, v) if not ctx.is_empty() else 1.0
	var buy_floor: int = EconomyRules.buy_price_floor_universal(cfg, v, p_loc, pkind, sf)
	var sell_ceil: int = EconomyRules.sell_price_ceil_universal(cfg, v, p_loc, pkind, sf, tar, sl)
	var hp: Dictionary = InteractionRules.haggle_prices(_gd, base_b, base_s, haggled, buy_floor, sell_ceil, false)
	return {"buy": int(hp.buy), "sell": int(hp.sell), "exempt": false, "buy_floor": buy_floor, "sell_ceil": sell_ceil}


func _tar_in(item: Dictionary, ctx: Dictionary) -> float:
	var origin: String = str(item.get("origin_market", ""))
	if origin == "" or origin == str(ctx.market):
		return 0.0
	var sect: Dictionary = _db.get_record(
		"sects", str(_db.get_record(WorldEconomy.TABLE, str(ctx.market)).get("sect_id", ""))
	)
	return EconomyRules.tariff(_gd.file(WorldEconomy.FILE), int(sect.get("dials", {}).get("openness", 2)))


func _sold_here(ctx: Dictionary) -> float:
	var m: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
	return float(m.get("player", {}).get("sold_at", {}).get(str(ctx.place), {}).get(str(ctx.k), 0.0))


func _place_demand_from_base(region_id: String, place_kind: String, base_d: float) -> float:
	var w: Dictionary = _gd.file(WorldEconomy.FILE).shop.w_place
	var w_p: float = float(w.get(place_kind, 1.0))
	var tot: float = 0.0
	for pid in _db.get_record("regions", region_id).get("places", []):
		var pr: Dictionary = _db.get_record("places", str(pid))
		if pr.is_empty():
			continue
		var pk: String = str(pr.get("kind", ""))
		if bool(pr.get("market", false)) or w.has(pk):
			tot += float(w.get(pk, 1.0))
	return maxf(1.0, base_d * w_p / maxf(1.0, tot if tot > 0.0 else w_p))


func _place_demand(ctx: Dictionary) -> float:
	var m: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
	var k: String = str(ctx.get("k", ""))
	var base_d: float = 0.0
	var is_raw: bool = (
		bool(ctx.raw) if ctx.has("raw") else m.get("regions", {}).get(str(ctx.region), {}).get("d_r", {}).has(k)
	)
	if is_raw:
		base_d = float(m.get("regions", {}).get(str(ctx.region), {}).get("d_r", {}).get(k, 0.0))
	elif k != "":
		var cr_map: Variant = m.get("crafted", null)
		if cr_map is Dictionary and (cr_map as Dictionary).has(k):
			var cr: Dictionary = (cr_map as Dictionary)[k] as Dictionary
			base_d = maxf(float(cr.get("d", 0.0)), float(cr.get("d_min", 0.0)))
	return _place_demand_from_base(str(ctx.region), str(ctx.kind), base_d)


func _book_trade(c: Character, ctx: Dictionary, value: float, price: int, buy: bool) -> int:
	var money := MoneyLedger.new(_db, c)
	var m_rec: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
	var pool: String = "pool:%s" % str(m_rec.sect_id)
	var pool_floor: float = maxf(0.0, float(m_rec.get("pool_reserve_floor", 0.0)))
	var moved: int = (
		int(money.transfer("player", pool, price, "shop_buy"))
		if buy
		else int(money.transfer_above_floor(pool, "player", price, pool_floor, "shop_sell"))
	)
	if buy and moved > 0:
		m_rec["turnover_player"] = float(m_rec.get("turnover_player", 0.0)) + moved
	if str(ctx.k) != "" and moved > 0:
		WorldEconomy.record_player_trade(_gd, _db, str(ctx.region), str(ctx.k), value, buy, str(ctx.good))
		if not buy:
			if not m_rec.has("player"):
				m_rec["player"] = {}
			if not m_rec.player.has("sold_at"):
				m_rec.player["sold_at"] = {}
			if not m_rec.player.sold_at.has(str(ctx.place)):
				m_rec.player.sold_at[str(ctx.place)] = {}
			m_rec.player.sold_at[str(ctx.place)][str(ctx.k)] = (
				float(m_rec.player.sold_at[str(ctx.place)].get(str(ctx.k), 0.0)) + value
			)
	return moved


func _stamp_bought_tags(rec: Dictionary, ctx: Dictionary) -> void:
	if not ctx.is_empty():
		rec["origin_market"] = str(ctx.market)
	var it_kind: String = str(rec.get("kind", ""))
	if bool(rec.get("shelf_protected", false)):
		rec.erase("shelf_protected")
		rec["shelf_origin"] = true
		rec["market_bought"] = true
	elif it_kind in ["cong_phap", "artifact_blueprint", "diagram_manual", "talisman_pattern"]:
		rec["shelf_origin"] = true
		if it_kind == "cong_phap":
			rec["market_bought"] = true


## Buys [param qty] units of [param item_id] from the market shelf at [param place_id] in one atomic transaction
## (market.md Rules 3, 8, 9, Formula F2, AC-MK-08c, AC-MK-09a).
## Enforces Embargo/Closed access, forbidden sect manual guard, `AC-TG-45` cargo cap, `AC-TG-51b` raw pre-draw cap,
## single-transfer `MoneyLedger` settlement (`gap == 0`), provenance stamping, and 8-key `add_or_merge`.
## Returns `{ok, reason, message, item_id, qty, unit_price, total_price}`.
func buy_bulk(c: Character, sheet: StatSheet, place_id: String, item_id: String, qty: int) -> Dictionary:
	var acc: Dictionary = market_access_check(place_id, c.sect_id)
	if not bool(acc.ok):
		return _fail_code(str(acc.reason), str(acc.message))
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != owner_of(place_id):
		return _fail_code("not_for_sale", "That item is not for sale here.")
	if not c.is_player and is_npc_trade_banned(item):
		return _fail_code("npc_trade_banned", "NPCs cannot acquire shelf-protected Rule 18 par manuals.")
	var avail_qty: int = maxi(1, int(item.get("qty", 1)))
	if qty < 1 or qty > avail_qty:
		return _fail_code("invalid_qty", "Invalid quantity %d (available %d)." % [qty, avail_qty])
	if is_forbidden_manual_here(item, place_id):
		return _fail_code("forbidden_sect_manual", "Forbidden sect manual — traders here refuse to touch it.")
	var add_w: int = item_weight_unit(_gd, item) * qty
	if add_w > 0 and cargo_weight(_gd, _db, c.id) + add_w > cargo_capacity(_gd, _db, c.id):
		return _fail_code("cargo_full", "Not enough carry capacity for %d× %s." % [qty, str(item.get("name", item_id))])
	var ctx := _shop_ctx(item, _db.get_record("places", place_id))
	var v_unit: float = float(_items.value_of(item))
	if not ctx.is_empty() and bool(ctx.raw) and str(ctx.good) != "":
		var m_rec: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
		var v_g: float = float(m_rec.get("classes", {}).get(str(ctx.k), {}).get("pool", {}).get(str(ctx.good), 0.0))
		var already: float = float(
			m_rec.get("player", {}).get("bought_g", {}).get(str(ctx.k), {}).get(str(ctx.good), 0.0)
		)
		if already + float(qty) * v_unit > v_g + 1e-6:
			return _fail_code(
				"pool_exhausted",
				"Not enough %s left in this market's seasonal supply." % str(item.get("name", ctx.good))
			)
	var unit_price: int = buy_price(c, sheet, item, place_id)
	var total_price: int = qty * unit_price
	if c.linh_thach < total_price:
		return _fail_code(
			"insufficient_stones", "%s costs %d linh thạch; you have %d." % [str(item.name), total_price, c.linh_thach]
		)
	var iname: String = str(item.get("name", item_id))
	if ctx.is_empty():
		c.linh_thach -= total_price
	else:
		_book_trade(c, ctx, float(qty) * v_unit, total_price, true)
	var bought_id: String = item_id
	if avail_qty > qty:
		item["qty"] = avail_qty - qty
		var copy: Dictionary = item.duplicate(true)
		copy.erase("id")
		copy["qty"] = qty
		copy["owner_id"] = c.id
		_stamp_bought_tags(copy, ctx)
		bought_id = add_or_merge(c, copy)
	else:
		_stamp_bought_tags(item, ctx)
		_db.set_owner(item, c.id)
		if ItemFactory.is_stackable(item):
			_db.remove("items", item_id)
			item.erase("id")
			bought_id = add_or_merge(c, item)
	var msg: String = (
		"Bought %s for %d linh thạch." % [iname, total_price]
		if qty == 1
		else "Bought %dx %s for %d linh thạch." % [qty, iname, total_price]
	)
	return {
		"ok": true,
		"reason": "",
		"message": msg,
		"item_id": bought_id,
		"qty": qty,
		"unit_price": unit_price,
		"total_price": total_price
	}


## Buys one unit (stacks split). Returns `{ok, reason, message, item_id, qty, unit_price, total_price}`.
func buy(c: Character, sheet: StatSheet, place_id: String, item_id: String) -> Dictionary:
	return buy_bulk(c, sheet, place_id, item_id, 1)


## Computes exact iterative Formula F2 bulk-sell payout quote for [param qty] units of [param item_id]
## at [param place_id] without mutating state (market.md Formula F2, AC-MK-09a).
## Early-exits when marginal unit price hits 1. Returns `{ok, reason, total, unit_prices, early_exited, is_single_crafted, pool_avail, capped_offer}`.
func sell_bulk_quote(c: Character, sheet: StatSheet, place_id: String, item_id: String, qty: int) -> Dictionary:
	var vchk: Dictionary = validate_outbound_item(c, place_id, item_id, true)
	if not bool(vchk.ok):
		return _fail_code(str(vchk.reason), str(vchk.message), {"total": 0})
	var item: Dictionary = vchk.item
	var avail_qty: int = maxi(1, int(item.get("qty", 1)))
	if qty < 1 or qty > avail_qty:
		return _fail_code("invalid_qty", "Invalid quantity %d (available %d)." % [qty, avail_qty], {"total": 0})
	if bool(item.get("is_phu_bao", false)):
		var pbq: Dictionary = phu_bao_collector_quote(c, item, place_id)
		return {
			"ok": bool(pbq.ok),
			"reason": str(pbq.get("reason", "")),
			"branch": int(pbq.get("branch", 0)),
			"total": int(pbq.get("offer_raw", 0)),
			"offer_raw": int(pbq.get("offer_raw", 0)),
			"slip_eff": float(pbq.get("slip_eff", 1.0)),
			"early_exited": false,
			"is_single_crafted": false,
			"is_phu_bao": true,
			"pool_avail": int(pbq.get("pool_avail", 0)),
			"capped_offer": int(pbq.get("capped_offer", 0)),
			"is_capped": bool(pbq.get("is_capped", false)),
			"shortfall": int(pbq.get("shortfall", 0)),
		}
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var place: Dictionary = _db.get_record("places", place_id)
	var ctx := _shop_ctx(item, place)
	var total: int = 0
	var early_exited: bool = false
	var v_unit: float = float(_items.value_of(item))
	if is_linh_thach_khoang(item):
		total = qty * int(cfg.shop.get("linh_thach_khoang_sell", 7))
	elif ctx.is_empty() or not _has_slip_class(ctx):
		total = qty * sell_price(c, sheet, item, place_id)
	else:
		var eps_kind: String = WorldEconomy.kind_of_class(str(ctx.k))
		var dp: float = _vip_dp(c, place, ctx)
		var q_start: float = _sold_here(ctx)
		var tar: float = _tar_in(item, ctx)
		var p_loc: float = float(ctx.p_loc)
		var sf: float = float(ctx.sf)
		var is_raw: bool = bool(ctx.raw)
		var pkind: String = str(ctx.kind)
		var mi: float = _mi_luc_of(c, sheet)
		var st: float = 0.0 if is_raw else _standing_for(c, place, ctx)
		var s_pct: float = sheet.total("sell_price_pct") if sheet != null else 0.0
		for j in qty:
			var sl: float = EconomyRules.slip(cfg, eps_kind, q_start + float(j) * v_unit, v_unit, dp)
			var up: int = EconomyRules.sell_price(cfg, v_unit, p_loc, is_raw, pkind, mi, st, sf, tar, sl, s_pct)
			if up <= 1:
				total += (qty - j)
				early_exited = true
				break
			total += up
	var is_single_crafted: bool = not ctx.is_empty() and qty == 1 and not bool(ctx.raw) and str(ctx.k) != ""
	var pool_avail: int = -1
	var capped_offer: int = total
	if not ctx.is_empty():
		var m_q: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
		var pool: String = "pool:%s" % str(m_q.sect_id)
		var pool_floor_q: float = maxf(0.0, float(m_q.get("pool_reserve_floor", 0.0)))
		pool_avail = maxi(0, int(floorf(maxf(0.0, MoneyLedger.new(_db, c).balance(pool) - pool_floor_q))))
		if is_single_crafted and pool_avail < total:
			capped_offer = maxi(0, pool_avail)
	return {
		"ok": true,
		"reason": "",
		"total": total,
		"early_exited": early_exited,
		"is_single_crafted": is_single_crafted,
		"is_phu_bao": false,
		"pool_avail": pool_avail,
		"capped_offer": capped_offer,
		"is_capped": is_single_crafted and pool_avail >= 0 and pool_avail < total,
	}


## Read-only single-unit sell quote convenience wrapper delegating to [method sell_bulk_quote] (`qty = 1`).
func quote_sell(c: Character, sheet: StatSheet, place_id: String, item_id: String) -> Dictionary:
	return sell_bulk_quote(c, sheet, place_id, item_id, 1)


## Sells [param qty] units of [param item_id] at [param place_id] using exact iterative Formula F2 slippage
## (market.md Rules 7-8, Formula F2, AC-MK-08a, AC-MK-09a, AC-MK-09b).
## - Raw goods and ALL `qty > 1` bulk sales refuse atomically on pool shortfall.
## - Single-unit (`qty == 1`) ordinary crafted sales facing pool shortfall (`1 <= pool_avail < offer_raw`) return
##   `needs_confirm: true` (`AC-TG-26`) until confirmed via `opts.confirm_shortfall = true`, then pay `pool_avail`
##   while booking full `V` to `P_eff` and `sold_at`.
## - Unbound `charges >= 1` *Phù Bảo* delegate to [method sell_phu_bao_collector].
func sell_bulk(
	c: Character, sheet: StatSheet, place_id: String, item_id: String, qty: int, opts: Dictionary = {}
) -> Dictionary:
	var vchk: Dictionary = validate_outbound_item(c, place_id, item_id, true)
	if not bool(vchk.ok):
		return _fail_code(str(vchk.reason), str(vchk.message), {"paid": 0})
	var item: Dictionary = vchk.item
	var avail_qty: int = maxi(1, int(item.get("qty", 1)))
	if qty < 1 or qty > avail_qty:
		return _fail_code("invalid_qty", "Invalid quantity %d (available %d)." % [qty, avail_qty], {"paid": 0})
	if bool(item.get("is_phu_bao", false)):
		return sell_phu_bao_collector(c, place_id, item_id, opts)
	if bool(vchk.get("is_natal", false)) and not bool(opts.get("confirm_natal", true)):
		return _fail_code(
			"natal_confirm_required",
			(
				"Confirm breaking your Natal Treasure bond (%d seasons) to sell %s."
				% [int(vchk.get("natal_seasons", 0)), str(item.get("name", item_id))]
			),
			{"needs_confirm": true, "natal_seasons": int(vchk.get("natal_seasons", 0)), "paid": 0}
		)
	var qres: Dictionary = sell_bulk_quote(c, sheet, place_id, item_id, qty)
	if not bool(qres.ok):
		return qres
	var offer_raw: int = int(qres.total)
	var ctx := _shop_ctx(item, _db.get_record("places", place_id))
	var v_unit: float = float(_items.value_of(item))
	var paid: int = offer_raw
	var capped: bool = false
	var iname: String = str(item.get("name", item_id))
	if ctx.is_empty():
		c.linh_thach += offer_raw
	else:
		var pool_avail: int = int(qres.pool_avail)
		if pool_avail < offer_raw:
			if not bool(qres.is_single_crafted):
				return _fail_code(
					"pool_insufficient",
					"The traders here cannot pay %d linh thạch for %s this season." % [offer_raw, iname],
					{"offer_raw": offer_raw, "pool_avail": pool_avail, "paid": 0}
				)
			if pool_avail < 1:
				return _fail_code(
					"pool_empty",
					"The traders here have no spirit stones left this season.",
					{"offer_raw": offer_raw, "capped_offer": 0, "paid": 0}
				)
			if not bool(opts.get("confirm_shortfall", false)):
				return _fail_code(
					"pool_shortfall_confirm",
					"Pool can pay %d of %d linh thạch — forfeit %d?" % [pool_avail, offer_raw, offer_raw - pool_avail],
					{
						"needs_confirm": true,
						"offer_raw": offer_raw,
						"capped_offer": pool_avail,
						"shortfall": offer_raw - pool_avail,
						"paid": 0
					}
				)
			paid = _book_trade(c, ctx, float(qty) * v_unit, pool_avail, false)
			capped = true
		else:
			paid = _book_trade(c, ctx, float(qty) * v_unit, offer_raw, false)
	if avail_qty > qty:
		item["qty"] = avail_qty - qty
	else:
		_db.remove("items", item_id)
		clear_natal_on_voluntary_outbound(c, item_id)
		SideTree.refund_item_tree(c, item_id)
	var sync_events: Array = (
		Array(Talismans.sync_slotted_loadout(_db, c, [item_id]).get("events", []))
		if str(item.get("kind", "")) == "talisman"
		else []
	)
	var msg: String = (
		"Sold %s for %d linh thạch." % [iname, paid]
		if qty == 1
		else "Sold %dx %s for %d linh thạch." % [qty, iname, paid]
	)
	return {
		"ok": true,
		"reason": "",
		"message": msg,
		"paid": paid,
		"offer_raw": offer_raw,
		"capped_offer": paid,
		"capped": capped,
		"qty": qty,
		"early_exited": bool(qres.get("early_exited", false)),
		"sync_events": sync_events
	}


## Sells one unit of an owned item at a market place. Returns `{ok, reason, message, paid, ...}`.
func sell(c: Character, sheet: StatSheet, place_id: String, item_id: String, opts: Dictionary = {}) -> Dictionary:
	return sell_bulk(c, sheet, place_id, item_id, 1, opts)


static func _pb_quote(
	ok: bool,
	reason: String,
	branch: int,
	v_pb: int,
	slip_eff: float,
	offer_raw: int,
	capped_offer: int,
	pool_avail: int,
	is_capped: bool,
	shortfall: int,
	sect_id: String = ""
) -> Dictionary:
	var out := {
		"ok": ok,
		"reason": reason,
		"branch": branch,
		"value_of": v_pb,
		"slip_eff": slip_eff,
		"offer_raw": offer_raw,
		"capped_offer": capped_offer,
		"pool_avail": pool_avail,
		"is_capped": is_capped,
		"shortfall": shortfall
	}
	if sect_id != "":
		out["sect_id"] = sect_id
	return out


## Read-only preview quote for exact 3-branch *Phù Bảo* private collector resale (market.md Formula F4,
## talismans.md F5, AC-MK-08b, AC-TG-26). Never mutates `(talisman, 4)` `sell_pl`, `S`, or `q_sold`.
func phu_bao_collector_quote(c: Character, item: Dictionary, place_id: String = "") -> Dictionary:
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var ratio: float = float(cfg.shop.get("phu_bao_collector_ratio", cfg.shop.get("sr_fin", 0.6)))
	if item.is_empty() or not bool(item.get("is_phu_bao", false)):
		return _pb_quote(false, "not_phu_bao", 0, 0, 1.0, 0, 0, 0, false, 0)
	if int(item.get("charges", 0)) <= 0:
		return _pb_quote(false, "spent_phu_bao", 0, 0, 1.0, 0, 0, 0, false, 0)
	var eff_pid: String = place_id if place_id != "" else (c.location_id if c != null else "")
	var place: Dictionary = _db.get_record("places", eff_pid)
	var v_pb: int = _items.value_of(item)
	if v_pb <= 0:
		return _pb_quote(false, "spent_phu_bao", 0, 0, 1.0, 0, 0, 0, false, 0)
	if _db.count(WorldEconomy.TABLE) == 0:
		if place.is_empty() or not bool(place.get("market", false)):
			return _pb_quote(false, "no_market", 1, v_pb, 1.0, 0, 0, 0, false, 0)
		var offer_b1: int = maxi(1, int(floor(float(v_pb) * ratio)))
		return _pb_quote(true, "", 1, v_pb, 1.0, offer_b1, offer_b1, offer_b1, false, 0)
	var sect_id: String = MoneyLedger.market_sect_of(_db, eff_pid)
	if sect_id == "":
		return _pb_quote(
			false, "no_regional_market", 2, v_pb, 1.0, maxi(1, int(floor(float(v_pb) * ratio))), 0, 0, false, 0
		)
	var acc: Dictionary = market_access_check(eff_pid, c.sect_id if c != null else "")
	if not bool(acc.ok):
		return _pb_quote(false, str(acc.reason), 3, v_pb, 1.0, 0, 0, 0, false, 0)
	var m: Dictionary = _db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(sect_id))
	var slip_eff: float = 1.0
	var cr_v: Variant = m.get("crafted", null)
	if cr_v is Dictionary and (cr_v as Dictionary).has("talisman4"):
		var t4: Dictionary = (cr_v as Dictionary)["talisman4"] as Dictionary
		var dp_t4: float = _place_demand_from_base(
			str(place.get("region_id", "")),
			str(place.get("kind", "")),
			maxf(float(t4.get("d", 0.0)), float(t4.get("d_min", 0.0)))
		)
		slip_eff = EconomyRules.slip_read_only(
			cfg, "talisman", float(m.get("player", {}).get("sold_at", {}).get(eff_pid, {}).get("talisman4", 0.0)), dp_t4
		)
	var offer_raw: int = maxi(1, int(floor(float(v_pb) * ratio * slip_eff)))
	var pb_floor: float = maxf(0.0, float(m.get("pool_reserve_floor", 0.0)))
	var pool_avail: int = maxi(0, int(floorf(maxf(0.0, MoneyLedger.new(_db, c).balance("pool:%s" % sect_id) - pb_floor))))
	if pool_avail < 1:
		return _pb_quote(false, "pool_empty", 3, v_pb, slip_eff, offer_raw, 0, 0, true, offer_raw, sect_id)
	var capped_offer: int = mini(pool_avail, offer_raw)
	return _pb_quote(
		true,
		"",
		3,
		v_pb,
		slip_eff,
		offer_raw,
		capped_offer,
		pool_avail,
		capped_offer < offer_raw,
		maxi(0, offer_raw - capped_offer),
		sect_id
	)


## Structured [Breakdown] for *Phù Bảo* private collector resale (ADR-0013, market.md F4).
func phu_bao_collector_breakdown(c: Character, item: Dictionary, place_id: String = "") -> Breakdown:
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var ratio: float = float(cfg.shop.get("phu_bao_collector_ratio", cfg.shop.get("sr_fin", 0.6)))
	var q: Dictionary = phu_bao_collector_quote(c, item, place_id)
	var b := Breakdown.new("Phù Bảo collector offer")
	var v_pb: int = int(q.get("value_of", 0))
	if v_pb <= 0:
		b.base("Unavailable", 0.0)
		return b
	b.base("Charge-prorated value", float(v_pb))
	b.mul("Collector ratio", ratio)
	var sl: float = float(q.get("slip_eff", 1.0))
	if sl < 1.0 - 1e-9:
		b.mul("Tier-4 talisman slippage (read-only)", sl)
	var offer_raw: int = int(q.get("offer_raw", 0))
	if absf(float(offer_raw) - b.total) > 1e-9:
		b.add("Rounding (floor)", float(offer_raw) - b.total)
	if bool(q.get("is_capped", false)) and int(q.get("branch", 0)) == 3:
		b.clamp_to(-INF, float(int(q.get("capped_offer", 0))), "Pool liquidity cap", "ceil")
	return b


const _PB_ERR_MSGS := {
	"no_market": "There is no market here.",
	"no_regional_market": "No regional market collector operates here.",
	"market_embargoed": "This market is embargoed to outsiders.",
	"market_closed": "This market is closed.",
	"pool_empty": "The traders here have no spirit stones left this season.",
}


## Executes exact 3-branch *Phù Bảo* private collector resale (market.md Rule 7 & F4, talismans.md F5, AC-MK-08b).
## Never mutates `(talisman, 4)` `sell_pl`, `S`, or `q_sold`. Requires `opts.confirm_shortfall = true` on Branch 3
## pool cap (`AC-TG-26`). Clears voluntary Natal bond if applicable.
func sell_phu_bao_collector(c: Character, place_id: String, item_id: String, opts: Dictionary = {}) -> Dictionary:
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty():
		return _fail_code("not_owned", "You do not own %s." % item_id, {"branch": 0, "paid": 0})
	if not bool(item.get("is_phu_bao", false)):
		return _fail_code(
			"not_phu_bao", "%s is not a Phù Bảo." % str(item.get("name", item_id)), {"branch": 0, "paid": 0}
		)
	var v_item: Dictionary = validate_outbound_item(c, place_id, item_id, false)
	if not bool(v_item.ok):
		return _fail_code(str(v_item.reason), str(v_item.message), {"branch": 0, "paid": 0})
	var q: Dictionary = phu_bao_collector_quote(c, item, place_id)
	var branch: int = int(q.get("branch", 0))
	if not bool(q.ok):
		var rsn: String = str(q.get("reason", "refused"))
		return _fail_code(
			rsn,
			str(_PB_ERR_MSGS.get(rsn, "Cannot sell Phù Bảo here.")),
			{
				"branch": branch,
				"offer_raw": int(q.get("offer_raw", 0)),
				"capped_offer": int(q.get("capped_offer", 0)),
				"slip_eff": float(q.get("slip_eff", 1.0)),
				"paid": 0,
			}
		)
	if bool(v_item.get("is_natal", false)) and not bool(opts.get("confirm_natal", true)):
		return _fail_code(
			"natal_confirm_required",
			"Confirm breaking your Natal Treasure bond to sell %s." % str(item.get("name", item_id)),
			{"needs_confirm": true, "branch": branch, "natal_seasons": int(v_item.get("natal_seasons", 0)), "paid": 0}
		)
	var offer_raw: int = int(q.offer_raw)
	var capped_offer: int = int(q.capped_offer)
	var is_capped: bool = bool(q.is_capped)
	if is_capped and not bool(opts.get("confirm_shortfall", false)):
		return _fail_code(
			"pool_shortfall_confirm",
			"Pool can pay %d of %d linh thạch — forfeit %d?" % [capped_offer, offer_raw, offer_raw - capped_offer],
			{
				"needs_confirm": true,
				"branch": branch,
				"offer_raw": offer_raw,
				"capped_offer": capped_offer,
				"shortfall": offer_raw - capped_offer,
				"slip_eff": float(q.slip_eff),
				"paid": 0,
			}
		)
	var paid: int
	if branch == 1:
		paid = MoneyLedger.player_take(_db, c, "", float(offer_raw), "phu_bao_sell")
	else:
		var pb_sid: String = str(q.get("sect_id", ""))
		var pb_floor: float = MoneyLedger.pool_reserve_floor_of(_db, pb_sid)
		paid = int(
			MoneyLedger.new(_db, c).transfer_above_floor(
				"pool:%s" % pb_sid, MoneyLedger.PLAYER, float(capped_offer), pb_floor, "phu_bao_sell"
			)
		)
	var iname: String = str(item.get("name", item_id))
	_db.remove("items", item_id)
	clear_natal_on_voluntary_outbound(c, item_id)
	SideTree.refund_item_tree(c, item_id)
	return {
		"ok": true,
		"reason": "",
		"branch": branch,
		"offer_raw": offer_raw,
		"capped_offer": capped_offer,
		"capped": is_capped,
		"slip_eff": float(q.slip_eff),
		"paid": paid,
		"sync_events": Array(Talismans.sync_slotted_loadout(_db, c, [item_id]).get("events", [])),
		"message": "Sold %s to private collector for %d linh thạch." % [iname, paid],
	}


## Gives [param item] to [param c], stacking stackable items (pills, materials, non-Phù-Bảo talismans,
## and artifact blueprints) onto an existing stack matching the canonical 8-key stack key
## (item-database.md Formulas G, market.md Rule 9). Non-stackable kinds never merge.
## Returns the id of the stack or new item.
func add_or_merge(c: Character, item: Dictionary) -> String:
	item["owner_id"] = c.id
	if ItemFactory.is_stackable(item):
		var key: Array = ItemFactory.stack_key(item)
		if not key.is_empty():
			for own in _db.items_of(c.id):
				if ItemFactory.is_stackable(own):
					var own_key: Array = ItemFactory.stack_key(own)
					if not own_key.is_empty() and own_key == key:
						own["qty"] = int(own.get("qty", 1)) + int(item.get("qty", 1))
						return str(own.id)
	return _db.add("items", item)


# --- Carry Capacity (AC-TG-45) ----------------------------------------------------


## Carry weight of a single unit (`qty == 1`) of [param item] (`storage` containers and planted herbs weigh 0).
static func item_weight_unit(gd: GameData, item: Dictionary) -> int:
	var kind: String = str(item.get("kind", ""))
	if kind == "storage" or (kind == "herb" and int(item.get("plot", -1)) >= 0):
		return 0
	if kind == "material":
		return maxi(0, int(gd.material(str(item.get("template", ""))).get("weight", item.get("weight", 1))))
	return maxi(0, int(item.get("weight", 1))) if item.has("weight") else 1


## Carry weight of one item record (including stack `qty`; `storage` containers and planted herbs weigh 0).
static func item_weight(gd: GameData, item: Dictionary) -> int:
	return item_weight_unit(gd, item) * maxi(1, int(item.get("qty", 1)))


## Current total carry weight of all carried items owned by [param owner_id] in [param db].
static func cargo_weight(gd: GameData, db: WorldDB, owner_id: String) -> int:
	var total: int = 0
	for it in db.items_of(owner_id):
		total += item_weight(gd, it)
	return total


## Maximum carry capacity of [param owner_id] (`30` base or the highest owned `storage` container capacity,
## trade-goods.md Rule 16a / market.md AC-TG-45).
static func cargo_capacity(gd: GameData, db: WorldDB, owner_id: String) -> int:
	var app_cfg: Dictionary = gd.file(WorldEconomy.FILE).get("appraisal", {})
	var cap: int = int(app_cfg.get("base_cargo_capacity", 30))
	var caps_by_r: Array = Array(app_cfg.get("storage_capacity_by_rarity", [150, 400, 1000, 2500, 6000, 15000]))
	for it in db.items_of(owner_id):
		if str(it.get("kind", "")) != "storage":
			continue
		var r: int = clampi(int(it.get("rarity", 1)), 1, maxi(1, caps_by_r.size()))
		var def_cap: int = (
			int(caps_by_r[clampi(r - 1, 0, maxi(0, caps_by_r.size() - 1))]) if not caps_by_r.is_empty() else 150
		)
		cap = maxi(cap, int(it.get("capacity", def_cap)))
	return cap


# --- Companion Stage-1 / Stage-2B Evaluation (market.md Rule 11 & F7, AC-SB-16) ---


static func _comp_eval(
	eligible: bool, fit_raw: float, g_eval: float, elem_match: float, tag_overlap: float, reason: String
) -> Dictionary:
	return {
		"eligible": eligible,
		"fit_raw": fit_raw,
		"g_eval": g_eval,
		"elem_match": elem_match,
		"tag_overlap": tag_overlap,
		"reason": reason
	}


## Evaluates Stage-1 static compatibility (`fit_raw`) and Stage-2B deterministic domain-fit (`g_eval`)
## for an NPC record [param npc] considering a `beast_egg` or `insect_brood` [param item]
## (design/gdd/market.md Rule 11 & Formula F7; design/gdd/spirit-beasts.md Rules 6, 8, AC-SB-16).
## Pure read-only: never mutates [param npc] or [param db].
## Returns `{eligible, fit_raw, g_eval, elem_match, tag_overlap, reason}`.
static func evaluate_companion_offer(gd: GameData, db: WorldDB, npc: Dictionary, item: Dictionary) -> Dictionary:
	var kind: String = str(item.get("kind", ""))
	if kind != "beast_egg" and kind != "insect_brood":
		return _comp_eval(false, 0.0, 0.0, 0.0, 0.0, "not_companion_item")
	var bt_cfg: Dictionary = gd.file("creatures_linh_thu")
	var lt_cfg: Dictionary = gd.file("creatures_linh_trung")
	var npc_realm: int = int(npc.get("realm_index", 0))
	var skills: Dictionary = npc.get("skills", {}) as Dictionary if npc.get("skills", null) is Dictionary else {}
	var ngu_thu_lv: int = (
		int((skills.get("ngu_thu", {}) as Dictionary).get("level", 0))
		if skills.get("ngu_thu", null) is Dictionary
		else 0
	)
	var has_cap16: bool = Refinery.arr_has_int(Array(npc.get("capabilities", [])), 16)
	var raw_beasts: Array = Array(npc.get("beasts", []))
	var owned_beasts: int = 0
	for bid in raw_beasts:
		if (
			db == null
			or db.get_record("people", str(bid)).is_empty()
			or bool(db.get_record("people", str(bid)).get("alive", true))
		):
			owned_beasts += 1
	var th_map: Dictionary = npc.get("thien_phu", {}) if npc.get("thien_phu", null) is Dictionary else {}
	var max_beasts: int = (
		int(bt_cfg.get("max_beasts_base", 1))
		+ int(float(th_map.get("than_hon", 50.0)) / maxf(1.0, float(bt_cfg.get("than_hon_per_extra_beast", 40.0))))
	)
	var colonies: Array = Array(npc.get("insect_colonies", []))
	var max_colonies: int = (
		int(lt_cfg.get("colony_slots_base", 1))
		+ int(ngu_thu_lv / maxi(1, int(lt_cfg.get("colony_slots_per_skill_levels", 3))))
	)
	if has_cap16:
		var cap16_p: Dictionary = gd.capability(16).get("params", {})
		max_beasts += int(cap16_p.get("extra_beasts", 2))
		max_colonies += int(cap16_p.get("extra_colony_slots", 1))

	var reason: String = ""
	if kind == "beast_egg":
		if int(item.get("realm_index", 0)) > npc_realm:
			reason = "realm_too_high"
		elif max_beasts - owned_beasts < 1:
			reason = "no_free_beast_slot"
	else:
		var sp_id: String = str(item.get("species_id", ""))
		if int(item.get("tier", 0)) > npc_realm:
			reason = "realm_too_high"
		elif max_colonies - colonies.size() < 1:
			reason = "no_free_colony_slot"
		else:
			for col in colonies:
				if col is Dictionary and str((col as Dictionary).get("species_id", "")) == sp_id:
					reason = "duplicate_species"
					break

	var item_el: String = str(item.get("element", ""))
	var elem_match: float = 0.0
	if item_el != "":
		var lc_v: Variant = npc.get("linh_can", npc.get("root", {}))
		var lc: Dictionary = lc_v as Dictionary if lc_v is Dictionary else {}
		var els: Dictionary = lc.get("elements", {}) if lc.get("elements", null) is Dictionary else {}
		var vars: Dictionary = lc.get("variants", {}) if lc.get("variants", null) is Dictionary else {}
		var direct: bool = float(els.get(item_el, 0.0)) > 0.0 or float(vars.get(item_el, 0.0)) > 0.0
		var constituents: Array = Array(bt_cfg.get("variant_constituents", {}).get(item_el, []))
		var const_match: bool = false
		for cel in constituents:
			var cs: String = str(cel)
			if float(els.get(cs, 0.0)) > 0.0 or float(vars.get(cs, 0.0)) > 0.0:
				const_match = true
				break
		var cp_match: bool = false
		var main_k: String = str(npc.get("main_tech", ""))
		var techs_v: Variant = npc.get("techniques", {})
		if main_k != "" and techs_v is Dictionary and (techs_v as Dictionary).has(main_k):
			var td: Dictionary = (techs_v as Dictionary)[main_k] as Dictionary
			var def_d: Dictionary = td.get("def", td) as Dictionary if td.get("def", td) is Dictionary else td
			var cp_names: Array = Array(def_d.get("names", []))
			cp_match = cp_names.has(item_el)
			if not cp_match:
				for cel in constituents:
					if cp_names.has(str(cel)):
						cp_match = true
						break
		elem_match = 1.0 if (direct and cp_match) else (0.5 if (direct or const_match) else -0.70)

	var item_tags: Array = Array(item.get("tags", []))
	var tag_overlap: float = 0.50
	if not item_tags.is_empty():
		var npc_tags := {}
		if ngu_thu_lv > 0 or owned_beasts > 0 or not colonies.is_empty():
			for t in ["companion", "beast", "insect", "swarm"]:
				npc_tags[t] = true
			for col in colonies:
				if col is Dictionary and str((col as Dictionary).get("species_id", "")) != "":
					npc_tags[str((col as Dictionary).get("species_id", ""))] = true
			if db != null:
				for bid in raw_beasts:
					for bt in Array(db.get_record("people", str(bid)).get("tags", [])):
						npc_tags[str(bt)] = true
		var hits: int = 0
		for itg in item_tags:
			if npc_tags.has(str(itg)):
				hits += 1
		tag_overlap = float(hits) / float(item_tags.size())

	var fit_raw: float = clampf(0.50 * elem_match + 0.50 * tag_overlap, -0.35, 1.40)
	if reason != "" or fit_raw < 0.0:
		return _comp_eval(false, fit_raw, 0.0, elem_match, tag_overlap, reason if reason != "" else "negative_fit")
	if ngu_thu_lv <= 0:
		return _comp_eval(true, fit_raw, 0.0, elem_match, tag_overlap, "no_ngu_thu")
	var rt_fit: float = (
		clampf(float(int(item.get("rarity", 1)) - 2) / 3.0, 0.0, 1.0)
		if kind == "beast_egg"
		else clampf(float(int(item.get("tier", 0))) / 4.0, 0.0, 1.0)
	)
	return _comp_eval(
		true, fit_raw, clampf(0.30 + 0.30 * rt_fit + 0.30 * fit_raw, 0.0, 1.0), elem_match, tag_overlap, ""
	)


# --- Sect Beast Hall (Ngự Thú Đường — spirit-beasts.md Rules 6 & 8, AC-SB-16) -----


## Computes the Sect Beast Hall purchase price for a starter companion item:
## `ceil(sect_hall_price_mult * value - 1e-9)` (`144` LT for `120`-LT starter eggs/broods).
static func sect_beast_hall_price(gd: GameData, item: Dictionary) -> int:
	var mult: float = float(gd.file("creatures_linh_thu").get("sect_hall_price_mult", 1.2))
	return maxi(1, int(ceil(mult * float(ItemFactory.new(gd).value_of(item)) - 1e-9)))


## Deterministic starter T0 offers (`[beast_egg, insect_brood]`) available at an active sect's Beast Hall.
func sect_beast_hall_offers(sect_id: String) -> Array:
	var sect: Dictionary = _db.get_record("sects", sect_id)
	if sect.is_empty() or str(sect.get("status", "active")) != "active":
		return []
	var egg: Dictionary = _items.beast_egg(_sect_starter_family(sect), 1)
	var brood: Dictionary = _items.insect_brood(_sect_starter_species(sect), 0)
	return [
		{"offer_kind": "beast_egg", "item": egg, "price": sect_beast_hall_price(_gd, egg)},
		{"offer_kind": "insect_brood", "item": brood, "price": sect_beast_hall_price(_gd, brood)},
	]


## Purchases 1 starter T0 `beast_egg` or `insect_brood` per life per active sect from the Sect Beast Hall
## (*Ngự Thú Đường*, spirit-beasts.md Rules 6 & 8, AC-SB-16).
## Enforces Look-only lock, active sect, 1-per-life per-sect claim limit, Embargo (`openness > 0 or c.sect_id == sect_id`),
## standing >= `sect_hall_min_standing` (`10`), carry cargo capacity (`AC-TG-45`), and upfront purse pre-check
## before transferring exact `price` via `MoneyLedger.player_pay(db, c, "sect:" + sect_id, price, "sect_beast_hall")`.
## Returns `{ok, reason, message, item_id, price, paid}`.
func buy_sect_beast_hall(
	c: Character, sect_id: String, offer_kind: String = "beast_egg", opts: Dictionary = {}
) -> Dictionary:
	if bool(opts.get("look_only", false)):
		return _fail("event_waiting", "Cannot purchase while an event waits.")
	var sect: Dictionary = _db.get_record("sects", sect_id)
	if sect.is_empty() or str(sect.get("status", "active")) != "active":
		return _fail("sect_inactive", "This sect is not active.")
	var sm := SectMembers.new(_gd, _db)
	var st_rec: Dictionary = _db.get_record(SectMembers.TABLE, "%s:%s" % [sect_id, c.id])
	if not st_rec.is_empty() and bool(st_rec.get("beast_hall_claimed", false)):
		return _fail("already_claimed", "You have already claimed a starter companion from this sect in this life.")
	if int(sect.get("dials", {}).get("openness", 2)) <= 0 and c.sect_id != sect_id:
		return _fail("sect_embargoed", "%s's Beast Hall is closed to outsiders." % str(sect.get("name", sect_id)))
	var min_st: float = float(_gd.file("creatures_linh_thu").get("sect_hall_min_standing", 10))
	var cur_st: float = sm.standing(sect_id, c.id)
	if cur_st < min_st:
		return _fail(
			"standing_too_low",
			"Requires standing >= %d with %s (have %.0f)." % [int(min_st), str(sect.get("name", sect_id)), cur_st]
		)
	var item: Dictionary
	if offer_kind == "beast_egg":
		item = _items.beast_egg(str(opts.get("family_id", _sect_starter_family(sect))), 1)
	elif offer_kind == "insect_brood":
		item = _items.insect_brood(str(opts.get("species_id", _sect_starter_species(sect))), 0)
	else:
		return _fail("invalid_offer", "Invalid Beast Hall offer kind '%s'." % offer_kind)
	if cargo_weight(_gd, _db, c.id) + item_weight(_gd, item) > cargo_capacity(_gd, _db, c.id):
		return _fail("cargo_full", "Not enough carry capacity for %s." % str(item.name))
	var price: int = sect_beast_hall_price(_gd, item)
	if c.linh_thach < price:
		return _fail(
			"insufficient_stones", "%s costs %d linh thạch; you have %d." % [str(item.name), price, c.linh_thach]
		)
	var paid: int = MoneyLedger.player_pay(_db, c, "sect:" + sect_id, price, "sect_beast_hall")
	sm.record(sect_id, c.id)["beast_hall_claimed"] = true
	return {
		"ok": true,
		"reason": "",
		"item_id": add_or_merge(c, item),
		"price": price,
		"paid": paid,
		"message":
		"Purchased %s from %s Beast Hall for %d linh thạch." % [str(item.name), str(sect.get("name", sect_id)), price],
	}


func _pick_sect_starter(
	sect: Dictionary, entries: Dictionary, order: Array, elem_key: String, fallback: String, hash_prefix: String
) -> String:
	if order.is_empty():
		order = entries.keys()
		order.sort()
	var sect_els: Array = _sect_elements(sect)
	var fit: Array = []
	for id_v in order:
		var sid: String = str(id_v)
		if not sect_els.is_empty() and sect_els.has(str((entries.get(sid, {}) as Dictionary).get(elem_key, ""))):
			fit.append(sid)
	var pool: Array = fit if not fit.is_empty() else order
	return (
		fallback
		if pool.is_empty()
		else str(pool[RngUtils.keyed_index(hash_prefix + str(sect.get("id", "")), pool.size())])
	)


func _sect_starter_family(sect: Dictionary) -> String:
	var bt_cfg: Dictionary = _gd.file("creatures_linh_thu")
	return _pick_sect_starter(
		sect,
		bt_cfg.get("beast_families", {}),
		Array(bt_cfg.get("family_inference_order", [])),
		"default_element",
		"crane_raptor",
		"sect_beast_hall:fam:"
	)


func _sect_starter_species(sect: Dictionary) -> String:
	return _pick_sect_starter(
		sect, _gd.file("creatures_linh_trung").get("species", {}), [], "element", "thiet_khai", "sect_beast_hall:sp:"
	)


static func _sect_elements(sect: Dictionary) -> Array:
	var out: Array = []
	var els_v: Variant = sect.get("elements", [])
	if els_v is Array:
		for e in els_v as Array:
			var es: String = str(e)
			if es != "" and not out.has(es):
				out.append(es)
	var single: String = str(sect.get("element", ""))
	if single != "" and not out.has(single):
		out.append(single)
	return out


# --- Hắc Thị (Black Market) Shadow Desk (Economy Polish T2-07 / Council D3c) -----

const SHADOW_OWNER_PREFIX := "black_market:"


## Owner id used for seasonal illicit Shadow Showcase lots at a Hắc Thị hub.
static func shadow_owner(place_id: String) -> String:
	return SHADOW_OWNER_PREFIX + place_id


## Resolves the authored `economy.json["black_markets"]["hubs"]` entry for [param place]
## (matching `continent_id`, numeric `id`, explicit `black_market_id`, or `place_name`).
## Returns `{}` if [param place] is not one of the 3 Hắc Thị hubs.
static func black_market_hub_for(gd: GameData, place: Dictionary) -> Dictionary:
	if gd == null or place.is_empty() or gd.registry == null or not gd.registry.has_file(WorldEconomy.FILE):
		return {}
	var bm_v: Variant = gd.file(WorldEconomy.FILE).get("black_markets", null)
	if not (bm_v is Dictionary):
		return {}
	var p_cid: int = int(place.get("continent_id", -1))
	var pid_s: String = str(place.get("id", "")).strip_edges()
	var pid_num: int = int(pid_s) if pid_s.is_valid_int() else -1
	var bm_id: String = str(place.get("black_market_id", "")).strip_edges()
	var p_name_l: String = str(place.get("name", "")).strip_edges().to_lower()
	for raw_h in Array((bm_v as Dictionary).get("hubs", [])):
		if not (raw_h is Dictionary):
			continue
		var h: Dictionary = raw_h as Dictionary
		var hpid: int = int(h.get("place_id", -1))
		if hpid >= 0 and (p_cid == hpid or pid_num == hpid):
			return h
		if bm_id != "" and str(h.get("id", "")) == bm_id:
			return h
		var hname_l: String = str(h.get("place_name", "")).strip_edges().to_lower()
		if hname_l != "" and p_name_l == hname_l:
			return h
	return {}


## Checks Hắc Thị Shadow Desk access at [param place_id]. Intentionally bypasses Sect Embargo
## (`openness == 0`) while still refusing non-hub places and destroyed/closed settlements.
func black_market_access_check(place_id: String) -> Dictionary:
	var place: Dictionary = _db.get_record("places", place_id)
	if place.is_empty():
		return _fail("unknown_place", "Unknown settlement.")
	if (
		bool(place.get("destroyed", false))
		or (place.has("destroyed_year") and place.get("destroyed_year", null) != null)
	):
		return _fail("market_closed", "This settlement has been destroyed.")
	if bool(place.get("closed", false)):
		return _fail("market_closed", "The shadow stalls here are shuttered.")
	var hub: Dictionary = black_market_hub_for(_gd, place)
	if hub.is_empty():
		return _fail("not_black_market", "No Hắc Thị shadow desk operates here.")
	return {"ok": true, "reason": "", "place": place, "hub": hub}


func _resolve_black_market_pool_id(place_id: String, hub: Dictionary) -> String:
	var m_sid: String = MoneyLedger.market_sect_of(_db, place_id)
	if m_sid != "" and _db.has_record(MoneyLedger.TABLE, "pool:" + m_sid):
		return "pool:" + m_sid
	var sov_key: String = str(hub.get("sovereign_sect", ""))
	if sov_key != "":
		if _db.has_record(MoneyLedger.TABLE, "pool:" + sov_key):
			return "pool:" + sov_key
		for s_v in _db.all("sects"):
			if s_v is Dictionary and str((s_v as Dictionary).get("key", "")) == sov_key:
				var sid: String = str((s_v as Dictionary).get("id", ""))
				if sid != "" and _db.has_record(MoneyLedger.TABLE, "pool:" + sid):
					return "pool:" + sid
	var place: Dictionary = _db.peek_record("places", place_id)
	for pk in ["holder", "sect_id"]:
		var psid: String = str(place.get(pk, ""))
		if psid != "" and _db.has_record(MoneyLedger.TABLE, "pool:" + psid):
			return "pool:" + psid
	return ""


func _find_sect_id_by_key_or_id(key_or_id: String) -> String:
	if key_or_id == "":
		return ""
	if not _db.peek_record("sects", key_or_id).is_empty():
		return key_or_id
	for s_v in _db.all("sects"):
		if s_v is Dictionary and str((s_v as Dictionary).get("key", "")) == key_or_id:
			return str((s_v as Dictionary).get("id", ""))
	return ""


## Decays [param p_rec]'s `thien_xu_heat` by `thien_xu_heat_decay_per_year` (default `1/yr`) for each
## full year elapsed since `thien_xu_heat_last_decay_year`, returning the updated heat stack count.
static func decay_thien_xu_heat_record(gd: GameData, p_rec: Dictionary, current_year: int) -> int:
	if p_rec.is_empty():
		return 0
	var cur_heat: int = maxi(0, int(p_rec.get("thien_xu_heat", 0)))
	if cur_heat <= 0:
		p_rec["thien_xu_heat"] = 0
		if current_year > 0:
			p_rec["thien_xu_heat_last_decay_year"] = current_year
		return 0
	if current_year <= 0:
		return cur_heat
	var last_y: int = int(p_rec.get("thien_xu_heat_last_decay_year", current_year))
	if not p_rec.has("thien_xu_heat_last_decay_year"):
		p_rec["thien_xu_heat_last_decay_year"] = current_year
		return cur_heat
	var elapsed: int = maxi(0, current_year - last_y)
	if elapsed <= 0:
		return cur_heat
	var bm_cfg: Dictionary = (
		gd.file(WorldEconomy.FILE).get("black_markets", {}) as Dictionary
		if (gd != null and gd.registry != null and gd.registry.has_file(WorldEconomy.FILE))
		else {}
	)
	var decay_per_yr: int = maxi(1, int(bm_cfg.get("thien_xu_heat_decay_per_year", 1)))
	var next_heat: int = maxi(0, cur_heat - elapsed * decay_per_yr)
	p_rec["thien_xu_heat"] = next_heat
	p_rec["thien_xu_heat_last_decay_year"] = current_year
	return next_heat


## Pure (ADR-0006) computation of [param person_id]'s effective `thien_xu_heat` at [param cur_year]
## without mutating [param db] or the person record.
static func effective_thien_xu_heat(gd: GameData, db: WorldDB, person_id: String, cur_year: int = -1) -> int:
	if db == null or person_id == "":
		return 0
	var p_rec: Dictionary = db.peek_record("people", person_id)
	if p_rec.is_empty():
		return 0
	var cur_heat: int = maxi(0, int(p_rec.get("thien_xu_heat", 0)))
	if cur_heat <= 0:
		return 0
	var yr: int = cur_year
	if yr <= 0:
		var wm: Dictionary = db.peek_record("world", "w_meta")
		yr = int(wm.get("year", -1))
	if yr <= 0 or not p_rec.has("thien_xu_heat_last_decay_year"):
		return cur_heat
	var last_y: int = int(p_rec.get("thien_xu_heat_last_decay_year", yr))
	var elapsed: int = maxi(0, yr - last_y)
	if elapsed <= 0:
		return cur_heat
	var bm_cfg: Dictionary = (
		gd.file(WorldEconomy.FILE).get("black_markets", {}) as Dictionary
		if (gd != null and gd.registry != null and gd.registry.has_file(WorldEconomy.FILE))
		else {}
	)
	var decay_per_yr: int = maxi(1, int(bm_cfg.get("thien_xu_heat_decay_per_year", 1)))
	return maxi(0, cur_heat - elapsed * decay_per_yr)


## Computes effective Hắc Thị scandal risk for [param c] at [param hub], folding in live `thien_xu_heat`
## (`+0.05 * heat`, capped at `+0.30` by `economy.json["black_markets"]`). Strictly pure (ADR-0006): never
## mutates `_db` or `people` records during read/quote calls.
func effective_black_market_scandal_risk(c: Character, hub: Dictionary, current_year: int = -1) -> float:
	var bm_cfg: Dictionary = _gd.file(WorldEconomy.FILE).get("black_markets", {}) as Dictionary
	var base_risk: float = float(hub.get("scandal_risk", bm_cfg.get("scandal_risk_base", 0.15)))
	var heat: int = effective_thien_xu_heat(_gd, _db, c.id, current_year) if c != null else 0
	var per_stack: float = maxf(0.0, float(bm_cfg.get("thien_xu_heat_risk_per_stack", 0.05)))
	var heat_cap: float = maxf(0.0, float(bm_cfg.get("thien_xu_heat_risk_cap", 0.30)))
	var heat_bonus: float = minf(heat_cap, float(heat) * per_stack)
	return clampf(base_risk + heat_bonus, 0.0, 1.0)


func _fence_pool_cap_status(pool_id: String, pool_bal: int, bm_cfg: Dictionary) -> Dictionary:
	var m_sid: String = pool_id.trim_prefix("pool:")
	var m_rec: Dictionary = _db.peek_record(WorldEconomy.TABLE, WorldEconomy.market_id(m_sid)) if m_sid != "" else {}
	var pool_start: float = float(m_rec.get("pool_start_of_season", 0.0)) if not m_rec.is_empty() else 0.0
	if pool_start < 1.0:
		pool_start = float(pool_bal)
	var cap_frac: float = clampf(float(bm_cfg.get("fence_pool_cap_frac", 0.25)), 0.01, 1.0)
	var season_cap: int = maxi(1, int(floor(cap_frac * pool_start))) if pool_start >= 1.0 else 0
	var pl_v: Variant = m_rec.get("player", null) if not m_rec.is_empty() else null
	var paid_so_far: int = int((pl_v as Dictionary).get("fence_paid_season", 0)) if pl_v is Dictionary else 0
	var cap_rem: int = maxi(0, season_cap - paid_so_far)
	var floor_f: float = maxf(0.0, float(m_rec.get("pool_reserve_floor", 0.0))) if not m_rec.is_empty() else 0.0
	var spendable_bal: int = maxi(0, int(floorf(maxf(0.0, float(pool_bal) - floor_f))))
	return {
		"market": m_rec,
		"season_cap": season_cap,
		"paid_so_far": paid_so_far,
		"cap_remaining": cap_rem,
		"avail": mini(spendable_bal, cap_rem),
	}


func _roll_black_market_scandal(
	c: Character,
	place_id: String,
	hub: Dictionary,
	action_tag: String,
	item: Dictionary,
	opts: Dictionary
) -> Dictionary:
	var bm_cfg: Dictionary = _gd.file(WorldEconomy.FILE).get("black_markets", {}) as Dictionary
	var year_ev: int = int(opts.get("year", int(_db.peek_record("world", "w_meta").get("year", 1200))))
	var sea_ev: int = int(opts.get("season", int(_db.peek_record("world", "w_meta").get("season", 0))))
	var risk: float = effective_black_market_scandal_risk(c, hub, year_ev)
	var roll: float
	if opts.has("scandal_roll_override"):
		roll = float(opts.get("scandal_roll_override", 1.0))
	elif opts.get("rng", null) is RandomNumberGenerator:
		roll = (opts["rng"] as RandomNumberGenerator).randf()
	else:
		var srng := RandomNumberGenerator.new()
		srng.seed = RngUtils.stable_hash(
			"bm_scandal:%d:%s:%s:%s:%d:%d"
			% [_resolve_game_seed(null, opts.get("game_seed", null)), str(hub.get("id", place_id)), action_tag, str(item.get("id", "")), year_ev, sea_ev]
		)
		roll = srng.randf()
	var busted: bool = roll < risk
	var out := {
		"busted": busted,
		"roll": roll,
		"scandal_risk": risk,
		"standing_delta": 0.0,
		"thien_xu_heat": 0,
		"sovereign_sect_id": "",
		"leak_id": "",
	}
	if not busted:
		return out

	var sov_hit: float = float(bm_cfg.get("black_market_scandal_standing_hit", -15.0))
	var tx_hit: float = float(bm_cfg.get("black_market_thien_xu_standing_hit", -10.0))
	var sm := SectMembers.new(_gd, _db)
	var sov_sid: String = _find_sect_id_by_key_or_id(str(hub.get("sovereign_sect", "")))
	if sov_sid == "":
		sov_sid = MoneyLedger.market_sect_of(_db, place_id)
	if sov_sid != "":
		var st_rec: Dictionary = sm.record(sov_sid, c.id)
		st_rec["standing"] = maxf(-100.0, float(st_rec.get("standing", 0.0)) + sov_hit)
		_db.put(SectMembers.TABLE, st_rec)
		out["standing_delta"] = sov_hit
		out["sovereign_sect_id"] = sov_sid

	var tx_sid: String = _find_sect_id_by_key_or_id("thien_xu")
	if tx_sid != "" and tx_sid != sov_sid:
		var tx_rec: Dictionary = sm.record(tx_sid, c.id)
		tx_rec["standing"] = maxf(-100.0, float(tx_rec.get("standing", 0.0)) + tx_hit)
		_db.put(SectMembers.TABLE, tx_rec)

	var p_rec: Dictionary = _db.get_record("people", c.id)
	var base_heat: int = (
		decay_thien_xu_heat_record(_gd, p_rec, year_ev)
		if not p_rec.is_empty()
		else 0
	)
	var new_heat: int = base_heat + 1
	if not p_rec.is_empty():
		p_rec["thien_xu_heat"] = new_heat
		p_rec["thien_xu_heat_last_decay_year"] = year_ev
	out["thien_xu_heat"] = new_heat

	var owner_sect_id: String = str(item.get("sect_owner_id", ""))
	if owner_sect_id != "":
		out["leak_id"] = MarketPavilion.arm_manual_leak(
			_gd, _db, owner_sect_id, c.id, "", place_id, str(item.get("id", "")),
			str(item.get("name", "")), year_ev, sea_ev, "black_market"
		)

	var item_disp: String = str(item.get("name", item.get("id", "")))
	var hub_id_s: String = str(hub.get("id", ""))
	var hub_name_en: String = str(hub.get("name_en", hub_id_s if hub_id_s != "" else place_id))
	var hub_name_vi: String = str(hub.get("name_vi", hub_name_en))
	var hub_disp: String = hub_name_en
	_db.log_event(
		year_ev,
		sea_ev,
		"scandal",
		"%s was spotted trading contraband (%s) at %s." % [c.name, item_disp, hub_disp],
		[c.id],
		[place_id],
		[],
		{
			"hub_id": hub_id_s,
			"hub_name_en": hub_name_en,
			"hub_name_vi": hub_name_vi,
			"action": action_tag,
			"sovereign_sect_id": sov_sid,
			"thien_xu_heat": new_heat,
			"text_key": "history.black_market_scandal",
			"text_params": {
				"actor": c.name,
				"item": item_disp,
				"hub": hub_disp,
				"hub_id": hub_id_s,
				"hub_name_en": hub_name_en,
				"hub_name_vi": hub_name_vi,
				"heat": new_heat,
			},
		}
	)
	return out


## Read-only quote for fencing one unit of [param item_id] at a Hắc Thị hub (`fence_buyback_mult = 0.70-0.75x`,
## strictly bounded by local black-market pool liquidity and seasonal 25% pool cap with zero minting).
func fence_quote(c: Character, place_id: String, item_id: String) -> Dictionary:
	var acc: Dictionary = black_market_access_check(place_id)
	if not bool(acc.ok):
		return acc
	var hub: Dictionary = acc.hub as Dictionary
	var v_item: Dictionary = validate_npc_outbound(c, place_id, item_id)
	if not bool(v_item.ok):
		return _fail(str(v_item.reason), str(v_item.message))
	var item: Dictionary = v_item.item as Dictionary
	if bool(item.get("destroyed", false)):
		return _fail("not_owned", "That item is no longer available.")
	var is_hot_or_contraband: bool = (
		str(item.get("sect_owner_id", "")).strip_edges() != ""
		or str(item.get("contraband_tag", "")).strip_edges() != ""
		or (item.get("contraband_tags") is Array and not (item.get("contraband_tags") as Array).is_empty())
	)
	if not MarketAppraisal.is_non_fungible(_gd, item) and not is_hot_or_contraband:
		return _fail(
			"fungible_item",
			"The shadow broker only fences non-fungible gear, stolen sect goods, or contraband."
		)
	var v_app: int = MarketAppraisal.v_appraised(_gd, item)
	if v_app <= 0:
		v_app = maxi(0, _items.value_of(item))
	if v_app <= 0:
		return _fail("worthless_item", "The shadow broker refuses a worthless item.")
	var bm_cfg: Dictionary = _gd.file(WorldEconomy.FILE).get("black_markets", {}) as Dictionary
	var fence_mult: float = float(hub.get("fence_buyback_mult", bm_cfg.get("default_fence_buyback_mult", 0.72)))
	var offer_raw: int = maxi(1, int(floor(float(v_app) * fence_mult)))
	var pool_id: String = _resolve_black_market_pool_id(place_id, hub)
	if pool_id == "":
		return _fail("no_pool", "No local black-market reserve pool is available here.")
	var pool_bal: int = maxi(0, int(floor(MoneyLedger.new(_db, c).balance(pool_id))))
	var cap_stat: Dictionary = _fence_pool_cap_status(pool_id, pool_bal, bm_cfg)
	var pool_avail: int = int(cap_stat.avail)
	if pool_avail < 1:
		var empty_reason: String = "fence_season_cap" if pool_bal >= 1 else "pool_empty"
		return _fail(
			empty_reason,
			"The shadow broker's purse is dry this season.",
			{
				"offer_raw": offer_raw,
				"capped_offer": 0,
				"pool_avail": 0,
				"pool_balance": pool_bal,
				"fence_season_cap": int(cap_stat.season_cap),
				"fence_cap_remaining": int(cap_stat.cap_remaining),
				"pool_id": pool_id,
			}
		)
	var capped_offer: int = mini(pool_avail, offer_raw)
	return {
		"ok": true,
		"reason": "",
		"hub_id": str(hub.get("id", "")),
		"hub_name": str(hub.get("name_en", hub.get("name_vi", ""))),
		"hub_name_en": str(hub.get("name_en", hub.get("name_vi", ""))),
		"hub_name_vi": str(hub.get("name_vi", hub.get("name_en", ""))),
		"pool_id": pool_id,
		"pool_avail": pool_avail,
		"pool_balance": pool_bal,
		"fence_season_cap": int(cap_stat.season_cap),
		"fence_paid_season": int(cap_stat.paid_so_far),
		"fence_cap_remaining": int(cap_stat.cap_remaining),
		"v_appraised": v_app,
		"fence_buyback_mult": fence_mult,
		"scandal_risk": effective_black_market_scandal_risk(c, hub),
		"offer_raw": offer_raw,
		"capped_offer": capped_offer,
		"is_capped": capped_offer < offer_raw,
		"shortfall": maxi(0, offer_raw - capped_offer),
		"is_natal": bool(v_item.get("is_natal", false)),
		"item": item,
	}


## Fences one unit of forbidden, provenance-capped, or hot gear at one of the 3 Hắc Thị hubs
## (`fence_buyback_mult = 0.70-0.75x`). Paid strictly out of the local market pool via [MoneyLedger]
## (zero minting, `|gap| == 0`, seasonal `<= 25%` pool cap), bypassing Sect Embargo, and rolling `scandal_risk`.
func fence_item(c: Character, place_id: String, item_id: String, opts: Dictionary = {}) -> Dictionary:
	var q: Dictionary = fence_quote(c, place_id, item_id)
	if not bool(q.ok):
		return q
	if bool(q.get("is_capped", false)) and not bool(opts.get("confirm_shortfall", false)):
		return _fail(
			"pool_shortfall_confirm",
			"Shadow broker can pay %d of %d linh thạch — forfeit %d?"
			% [int(q.capped_offer), int(q.offer_raw), int(q.shortfall)],
			{"needs_confirm": true, "offer_raw": int(q.offer_raw), "capped_offer": int(q.capped_offer), "shortfall": int(q.shortfall)}
		)
	var hub: Dictionary = black_market_hub_for(_gd, _db.get_record("places", place_id))
	var unit_item: Dictionary = MarketAppraisal.split_single_unit(_db, _db.get_record("items", item_id))
	var unit_id: String = str(unit_item.get("id", item_id))
	var was_split: bool = unit_id != item_id
	var payout: int = int(q.capped_offer)
	var ledger := MoneyLedger.new(_db, c)
	var m_sid: String = str(q.pool_id).trim_prefix("pool:")
	var floor_f: float = MoneyLedger.pool_reserve_floor_of(_db, m_sid)
	var paid: int = int(
		ledger.transfer_above_floor(str(q.pool_id), MoneyLedger.PLAYER, float(payout), floor_f, "black_market_fence")
	)
	if m_sid != "" and paid > 0:
		var m_rec: Dictionary = _db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(m_sid))
		if not m_rec.is_empty():
			if not (m_rec.get("player") is Dictionary):
				m_rec["player"] = {}
			var pm: Dictionary = m_rec["player"] as Dictionary
			pm["fence_paid_season"] = int(pm.get("fence_paid_season", 0)) + paid
	if not was_split:
		clear_natal_on_voluntary_outbound(c, unit_id)
		SideTree.refund_item_tree(c, unit_id)
	var scandal: Dictionary = _roll_black_market_scandal(c, place_id, hub, "fence", unit_item, opts)
	var iname: String = str(unit_item.get("name", unit_id))
	_db.remove("items", unit_id)
	return {
		"ok": true,
		"reason": "",
		"hub_id": str(q.hub_id),
		"hub_name": str(q.hub_name),
		"item_id": unit_id,
		"source_item_id": item_id,
		"split": was_split,
		"v_appraised": int(q.v_appraised),
		"fence_buyback_mult": float(q.fence_buyback_mult),
		"offer_raw": int(q.offer_raw),
		"paid": paid,
		"capped": bool(q.is_capped),
		"scandal": scandal,
		"message": (
			"Fenced %s at %s for %d linh thạch%s."
			% [iname, str(q.hub_name), paid, " (Spotted! Scandal triggered)" if bool(scandal.busted) else ""]
		),
	}


func _spawn_contraband_item(srng: RandomNumberGenerator, tag: String, hub: Dictionary) -> Dictionary:
	var item: Dictionary = {}
	match tag:
		"demonic_pill", "rare_venom", "sabre_poison":
			var pills: Array = []
			for r in _gd.recipes():
				if r is Dictionary:
					var eff_v: Variant = (r as Dictionary).get("effect", null)
					if eff_v is Dictionary and int((eff_v as Dictionary).get("max_uses", 0)) > 0:
						pills.append(str((r as Dictionary).get("id", "")))
			pills.sort()
			if not pills.is_empty():
				item = _items.pill(str(pills[srng.randi() % pills.size()]), 1, 1)
			else:
				item = _items.artifact(srng, srng.randi_range(2, 3), 2)
		"unrecorded_manual", "covert_manual", "soul_slip":
			var cp_tier: int = srng.randi_range(1, 2)
			item = _items.cong_phap(srng, cp_tier, [], "", {"kind": "secret"})
		"ruin_relic", "unsealed_fire_jade", "undeclared_ore":
			item = _items.artifact(srng, srng.randi_range(2, 3), srng.randi_range(2, 3))
		"forged_tally", "debt_bond", "caravan_contraband":
			item = _items.storage(srng.randi_range(2, 4))
		_:
			item = _items.artifact(srng, 2, 2)
	if not item.is_empty():
		item["contraband_tag"] = tag
		item["contraband_tags"] = [tag]
		item["black_market_hub_id"] = str(hub.get("id", ""))
		item["shelf_origin"] = true
	return item


## Returns the 2-3 seasonal embargo-bypassing illicit Shadow Showcase lots at a Hắc Thị hub,
## priced at `markup_mult` (`1.30-1.40x V_appraised`) and tagged with the hub's `contraband_tags`.
## When [param c] is provided, `scandal_risk` reflects heat-adjusted [method effective_black_market_scandal_risk]
## (pure, ADR-0006) alongside `base_scandal_risk`.
func shadow_showcase_lots(
	place_id: String, year: int, season: int = 0, game_seed: Variant = null, c: Character = null
) -> Array:
	var acc: Dictionary = black_market_access_check(place_id)
	if not bool(acc.ok):
		return []
	var place: Dictionary = acc.place as Dictionary
	var hub: Dictionary = acc.hub as Dictionary
	var spy: int = maxi(1, int(_gd.cultivation_rules().get("seasons_per_year", 4)))
	var s_abs: int = year * spy + season
	var owner: String = shadow_owner(place_id)
	var bm_cfg: Dictionary = _gd.file(WorldEconomy.FILE).get("black_markets", {}) as Dictionary
	var markup: float = float(hub.get("markup_mult", bm_cfg.get("default_markup_mult", 1.35)))
	var base_risk: float = float(hub.get("scandal_risk", bm_cfg.get("scandal_risk_base", 0.15)))
	var risk: float = effective_black_market_scandal_risk(c, hub, year) if c != null else base_risk

	if int(place.get("shadow_season", -1)) != s_abs:
		for old in _db.items_of(owner).duplicate():
			_db.remove("items", str(old.id))
		var srng := RandomNumberGenerator.new()
		srng.seed = RngUtils.stable_hash(
			"bm_lots:%d:%s:%d" % [_resolve_game_seed(null, game_seed), str(hub.get("id", place_id)), s_abs]
		)
		var tags: Array = Array(hub.get("contraband_tags", []))
		if tags.is_empty():
			tags = ["ruin_relic", "covert_manual"]
		var lot_count: int = srng.randi_range(2, mini(3, maxi(2, tags.size())))
		for li in lot_count:
			var tag: String = str(tags[(li + srng.randi()) % tags.size()])
			var it: Dictionary = _spawn_contraband_item(srng, tag, hub)
			if it.is_empty():
				continue
			var v_app: int = maxi(1, MarketAppraisal.v_appraised(_gd, it))
			var price: int = maxi(1, int(ceil(float(v_app) * markup - 1e-6)))
			it["owner_id"] = owner
			it["shadow_lot_id"] = "shadow_%s_%d_%d" % [str(hub.get("id", place_id)), s_abs, li + 1]
			it["shadow_v_appraised"] = v_app
			it["shadow_price"] = price
			_db.add("items", it)
		place["shadow_season"] = s_abs

	var out: Array = []
	for it in _db.items_of(owner):
		var v_app_i: int = int(it.get("shadow_v_appraised", maxi(1, MarketAppraisal.v_appraised(_gd, it))))
		var price_i: int = int(it.get("shadow_price", maxi(1, int(ceil(float(v_app_i) * markup - 1e-6)))))
		out.append({
			"lot_id": str(it.get("shadow_lot_id", it.get("id", ""))),
			"item_id": str(it.get("id", "")),
			"hub_id": str(hub.get("id", "")),
			"hub_name": str(hub.get("name_en", hub.get("name_vi", ""))),
			"hub_name_en": str(hub.get("name_en", hub.get("name_vi", ""))),
			"hub_name_vi": str(hub.get("name_vi", hub.get("name_en", ""))),
			"contraband_tag": str(it.get("contraband_tag", "")),
			"contraband_tags": Array(it.get("contraband_tags", [])).duplicate(),
			"v_appraised": v_app_i,
			"markup_mult": markup,
			"price": price_i,
			"base_scandal_risk": base_risk,
			"scandal_risk": risk,
			"item": it,
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.lot_id) < str(b.lot_id))
	return out


## Purchases an illicit Shadow Showcase lot [param lot_id] at a Hắc Thị hub (works even under Sect Embargo).
## Strictly MoneyLedger-conserved (`pool:<sect_id>`, zero minting) and rolls `scandal_risk`.
func buy_shadow_lot(
	c: Character, place_id: String, lot_id: String, year: int, season: int = 0, opts: Dictionary = {}
) -> Dictionary:
	var acc: Dictionary = black_market_access_check(place_id)
	if not bool(acc.ok):
		return acc
	var hub: Dictionary = acc.hub as Dictionary
	var lots: Array = shadow_showcase_lots(place_id, year, season, opts.get("game_seed", null))
	var chosen: Dictionary = {}
	for l_v in lots:
		var l: Dictionary = l_v as Dictionary
		if str(l.get("lot_id", "")) == lot_id or str(l.get("item_id", "")) == lot_id:
			chosen = l
			break
	if chosen.is_empty():
		return _fail("lot_not_found", "Shadow lot '%s' is no longer available." % lot_id)
	var item: Dictionary = _db.get_record("items", str(chosen.item_id))
	if item.is_empty():
		return _fail("lot_not_found", "Shadow lot item missing.")
	var price: int = int(chosen.price)
	if c.linh_thach < price:
		return _fail(
			"insufficient_stones",
			"This shadow lot costs %d linh thạch; you have %d." % [price, c.linh_thach],
			{"price": price}
		)
	var add_wt: int = item_weight(_gd, item)
	var cur_wt: int = cargo_weight(_gd, _db, c.id)
	var cap_wt: int = cargo_capacity(_gd, _db, c.id)
	if cur_wt + add_wt > cap_wt:
		return _fail(
			"cargo_full",
			"Not enough carry capacity (%d + %d > %d)." % [cur_wt, add_wt, cap_wt],
			{"cargo_weight": cur_wt, "cargo_capacity": cap_wt}
		)
	var pool_id: String = _resolve_black_market_pool_id(place_id, hub)
	if pool_id == "":
		return _fail("no_pool", "No local black-market reserve pool is available here.")
	var paid: int = MoneyLedger.player_pay(_db, c, pool_id, float(price), "black_market_buy")
	item.erase("shadow_lot_id")
	item.erase("shadow_price")
	item["black_market_bought"] = true
	_db.set_owner(item, c.id)
	var roll_opts: Dictionary = opts.duplicate()
	roll_opts["year"] = year
	roll_opts["season"] = season
	var scandal: Dictionary = _roll_black_market_scandal(c, place_id, hub, "buy_shadow", item, roll_opts)
	return {
		"ok": true,
		"reason": "",
		"hub_id": str(chosen.hub_id),
		"hub_name": str(chosen.hub_name),
		"lot_id": str(chosen.lot_id),
		"item_id": str(item.id),
		"contraband_tag": str(chosen.contraband_tag),
		"v_appraised": int(chosen.v_appraised),
		"markup_mult": float(chosen.markup_mult),
		"price": price,
		"paid": paid,
		"scandal": scandal,
		"message": (
			"Acquired contraband %s at %s for %d linh thạch%s."
			% [str(item.get("name", item.id)), str(chosen.hub_name), paid, " (Spotted! Scandal triggered)" if bool(scandal.busted) else ""]
		),
	}
