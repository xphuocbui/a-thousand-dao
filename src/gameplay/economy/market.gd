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


func _get_static_stock_pools() -> Dictionary:
	var gid: int = _gd.get_instance_id()
	if _stock_pools_gd_id == gid and not _stock_pools_cache.is_empty() \
			and is_instance_id_valid(_stock_pools_gd_id) and is_same(instance_from_id(_stock_pools_gd_id), _gd):
		return _stock_pools_cache
	var r_cnt: int = maxi(1, _gd.realms().size())
	var max_r: int = r_cnt - 1
	var pill_buckets: Array = []
	for _pi in r_cnt:
		pill_buckets.append([])
	for r in _gd.recipes():
		if not (r is Dictionary):
			continue
		var eff_v: Variant = r.get("effect", null)
		var eff: Dictionary = eff_v as Dictionary if eff_v is Dictionary else {}
		if str(eff.get("type", "")) == "breakthrough":
			continue
		if eff.has("max_uses"):
			continue
		var r_tier: int = int(r["tier"]) if r.has("tier") else clampi(CraftEconomy.tier_of(_gd, float(r.get("price", 1))) - 1, 0, max_r)
		r_tier = clampi(r_tier, 0, max_r)
		(pill_buckets[r_tier] as Array).append(r)

	var tal_buckets: Array = []
	for _ti in r_cnt:
		tal_buckets.append([])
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
			if tid == "" or tid == "pha_canh":
				continue
			if bool(t_def.get("is_phu_bao", false)) or not bool(t_def.get("market_shelved", true)):
				continue
			if bool(t_def.get("requires_pattern", false)):
				var t_hint: int = 1
				if str(t_def.get("tier_mode", "")) == "fixed" and t_def.get("fixed_tier", null) != null:
					t_hint = clampi(int(t_def.get("fixed_tier", 1)), 0, max_r)
				var pat_r: int = clampi(t_hint + 1, 2, 5)
				if pat_r >= 2 and pat_r <= 3:
					pat_pool.append({"id": tid, "tier_hint": t_hint})
				continue
			var t_mode: String = str(t_def.get("tier_mode", "scaled"))
			if t_mode == "fixed":
				var ft_v: Variant = t_def.get("fixed_tier", null)
				if ft_v != null:
					var ft: int = clampi(int(ft_v), 0, max_r)
					(tal_buckets[ft] as Array).append(t_def)
			else:
				for ti in r_cnt:
					(tal_buckets[ti] as Array).append(t_def)
		pat_pool.sort_custom(func(a, b): return str(a.id) < str(b.id))

	var bp_pool: Array = []
	if _gd.registry != null and _gd.registry.has_file("items_named"):
		for n_v in Array(_gd.file("items_named").get("named", [])):
			if not (n_v is Dictionary):
				continue
			var nd: Dictionary = n_v as Dictionary
			var nid: String = str(nd.get("id", ""))
			if nid != "" and int(nd.get("grade", -1)) == 1 and _items.is_craftable_named(nid):
				bp_pool.append(nid)
		bp_pool.sort()

	var dm_pool: Array = []
	if _gd.registry != null and _gd.registry.has_file("crafting_diagrams"):
		for d_v in Array(_gd.file("crafting_diagrams").get("diagrams", [])):
			if not (d_v is Dictionary):
				continue
			var dd: Dictionary = d_v as Dictionary
			var did: String = str(dd.get("id", ""))
			if did != "" and did != "truong_xa" and int(dd.get("grade", 99)) <= 1:
				dm_pool.append(did)
		dm_pool.sort()

	var fam_pool: Array = []
	if _gd.registry != null and _gd.registry.has_file("creatures_linh_thu"):
		var fams: Dictionary = _gd.file("creatures_linh_thu").get("beast_families", {}) as Dictionary
		fam_pool = fams.keys()
		fam_pool.sort()

	var sp_pool: Array = []
	if _gd.registry != null and _gd.registry.has_file("creatures_linh_trung"):
		var sp_map: Dictionary = _gd.file("creatures_linh_trung").get("species", {}) as Dictionary
		sp_pool = sp_map.keys()
		sp_pool.sort()

	_stock_pools_cache = {
		"pill_buckets": pill_buckets,
		"tal_buckets": tal_buckets,
		"has_tals": has_tals,
		"bp_pool": bp_pool,
		"dm_pool": dm_pool,
		"pat_pool": pat_pool,
		"fam_pool": fam_pool,
		"sp_pool": sp_pool,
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
				continue   # element values are not main herbs (Alchemy rule 11)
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
	restock_raw(place_id)   # raw goods: a view of the market's pools, each season (continent only)
	var cfg: Dictionary = _gd.session().market
	if place.has("stock_year") and year - int(place.stock_year) < int(cfg.get("restock_every_years", 1)):
		return
	var on_continent: bool = _db.count(WorldEconomy.TABLE) > 0 and not _shop_ctx({"kind": "herb", "template": "ngung_khi_thao"}, place).is_empty()
	for old in stock(place_id):
		if bool(old.get("shelf_protected", false)) or bool(old.get("reserved", false)):
			continue
		if on_continent and str(old.get("kind", "")) in ["herb", "material"]:
			continue
		_db.remove("items", str(old.id))
	var eff_seed: int = _resolve_game_seed(rng, game_seed)
	var srng := RandomNumberGenerator.new()
	srng.seed = RngUtils.stable_hash("mkt_stock:%d:%s:%d" % [eff_seed, place_id, year])
	var owner: String = owner_of(place_id)
	var barred: Array = breakthrough_main_herbs(_gd)

	# Track 1 off-continent fallback: raw herbs & materials when WorldEconomy is absent (or marketless region).
	if not on_continent:
		var herb_rmax: int = int(cfg.get("stock_herb_rarity_max", 4))
		var herbs: Array = _gd.herbs().filter(func(t): return int(t.get("rarity", 99)) <= herb_rmax and not barred.has(str(t.id)))
		if not herbs.is_empty():
			var h_weights: Array = herbs.map(func(x): return {"id": str(x.id), "weight": 1.0 / maxf(1.0, float(x.get("rarity", 1)))})
			var max_age: float = float(cfg.get("aged_herb_max_years", 60.0))
			for _i in int(cfg.get("stock_herbs", 6)):
				var t: Dictionary = RngUtils.weighted_pick(srng, h_weights)
				var h: Dictionary = _items.herb(str(t.id), RngUtils.range_f(srng, [0.0, max_age]))
				h["owner_id"] = owner
				_db.add("items", h)
		var mat_rmax: int = int(cfg.get("stock_material_rarity_max", 2))
		var mats: Array = _gd.materials().filter(func(m_rec): return int(m_rec.get("rarity", 99)) <= mat_rmax and str(m_rec.get("id", "")) != "linh_thach_khoang")
		if not mats.is_empty():
			var mat_qmax: int = maxi(1, int(cfg.get("stock_material_qty_max", 3)))
			for _i in int(cfg.get("stock_materials", 4)):
				var m_def: Dictionary = RngUtils.pick(srng, mats)
				var mt: Dictionary = _items.material(str(m_def.id), srng.randi_range(1, mat_qmax))
				mt["owner_id"] = owner
				_db.add("items", mt)

	# Track 2: Settlement-tiered yearly Tier-1 shelves (market.md Rule 4 & Formula F3).
	var place_kind: String = str(place.get("kind", ""))
	var profiles: Dictionary = cfg.get("by_place_kind", {}) as Dictionary if cfg.get("by_place_kind", null) is Dictionary else {}
	var prof: Dictionary = profiles.get(place_kind, profiles.get("town", {})) as Dictionary

	# 1. Common rolled gear: strictly T0-T1, grade <= 2, zero named/unique.
	var max_gear_tier: int = clampi(int(cfg.get("common_gear_max_tier", 1)), 0, 1)
	var max_gear_grade: int = clampi(int(cfg.get("common_gear_max_grade", 2)), 0, 2)
	var gear_weights: Array = Array(prof.get("gear_tier_weights", [75, 25] if place_kind == "village" else [45, 55]))
	for _i in int(prof.get("common_gear", 0)):
		var g_tier: int = clampi(_roll_weighted_index(srng, gear_weights), 0, max_gear_tier)
		var g_grade: int = clampi(_items.roll_grade(srng, max_gear_grade), 0, max_gear_grade)
		var art: Dictionary = _items.artifact(srng, g_tier, g_grade)
		art["owner_id"] = owner
		_db.add("items", art)

	# Consumable tier profile (repeatable pills & normal talismans).
	var max_r_c: int = maxi(0, _gd.realms().size() - 1)
	var max_c_tier: int = clampi(int(prof.get("max_tier_consumable", 1)), 0, max_r_c)
	var c_weights: Array = Array(prof.get("consumable_tier_weights", [65, 35]))

	var pools: Dictionary = _get_static_stock_pools()

	# 2. Repeatable pills: exclude breakthrough pills and permanent max_uses pills; CraftEconomy.tier_of - 1 indexing.
	var gp_tr_depth: int = int(floor(GreatProjects.region_trade_equiv(_gd, _db, str(place.get("region_id", ""))))) if _db.count(GreatProjects.TABLE) > 0 else 0
	var pill_count: int = int(prof.get("pills", 0)) + gp_tr_depth
	if pill_count > 0:
		var pill_buckets: Array = pools.pill_buckets
		var pq_max: int = maxi(0, int(cfg.get("stock_pill_quality_max", 1)))
		var pqty_max: int = maxi(1, int(cfg.get("stock_pill_qty_max", 3)))
		for _i in pill_count:
			var t: int = clampi(_roll_weighted_index(srng, c_weights), 0, max_c_tier)
			while t > 0 and (pill_buckets[t] as Array).is_empty():
				t -= 1
			var pool: Array = pill_buckets[t] as Array
			if pool.is_empty():
				continue
			var rec: Dictionary = RngUtils.pick(srng, pool)
			var p: Dictionary = _items.pill(str(rec.id), srng.randi_range(0, pq_max), srng.randi_range(1, pqty_max))
			p["owner_id"] = owner
			_db.add("items", p)

	# 3. Normal talismans: scaled (at rolled tier t) + fixed (fixed_tier == t); exclude pha_canh, Phù Bảo, unshelved, requires_pattern (suc_dia).
	var tal_count: int = int(prof.get("talismans", 0))
	if tal_count > 0 and bool(pools.has_tals):
		var tal_buckets: Array = pools.tal_buckets
		var tqty_max: int = maxi(1, int(cfg.get("stock_talisman_qty_max", 3)))
		for _i in tal_count:
			var t: int = clampi(_roll_weighted_index(srng, c_weights), 0, max_c_tier)
			while t > 0 and (tal_buckets[t] as Array).is_empty():
				t -= 1
			var pool: Array = tal_buckets[t] as Array
			if pool.is_empty():
				continue
			var t_def: Dictionary = RngUtils.pick(srng, pool)
			var tal: Dictionary = _items.talisman(str(t_def.id), srng.randi_range(1, tqty_max), t)
			tal["owner_id"] = owner
			_db.add("items", tal)

	# 4. Common cong_phap manuals (strictly T0-T1 commons_tiers, never authored/Tier-2).
	# Completed `tang_kinh_cac` Archive adds +1 (Stage 3) or +2 (R >= 4, hard-capped +2) manual/blueprint shelf slots.
	# Sect seats/halls whose sect declares `accepted_variants` also stock T0-T1 common manuals for each accepted variant.
	var cp_count: int = int(prof.get("cong_phap", 0)) + GreatProjects.archive_extra_slots(_gd, _db, place)
	var seat_acc_vars: Array = []
	if place_kind in ["great_seat", "sect_hall"]:
		var seat_sid: String = str(place.get("sect_id", place.get("holder", "")))
		var seat_sect: Dictionary = _db.get_record("sects", seat_sid) if seat_sid != "" else {}
		if not seat_sect.is_empty():
			seat_acc_vars = SectAdmission.accepted_variants_of(_gd, seat_sect)
	if cp_count > 0 or not seat_acc_vars.is_empty():
		var cp_tiers: Array = []
		for ct in Array(_gd.cong_phap_file().get("commons_tiers", [0, 1])):
			var cti: int = int(ct)
			if cti >= 0 and cti <= 1 and not cp_tiers.has(cti):
				cp_tiers.append(cti)
		if cp_tiers.is_empty():
			cp_tiers = [0, 1]
		var sec_chance: float = float(cfg.get("stock_secret_art_chance", 0.3))
		for _i in cp_count:
			var cp_tier: int = int(RngUtils.pick(srng, cp_tiers))
			var cp_kind: String = "secret" if RngUtils.chance(srng, sec_chance) else "main"
			var cp: Dictionary = _items.cong_phap(srng, cp_tier, [], "", {"kind": cp_kind, "root": root})
			cp["owner_id"] = owner
			_db.add("items", cp)
		for av_v in seat_acc_vars:
			var av_id: String = str(av_v)
			var av_tier: int = int(RngUtils.pick(srng, cp_tiers))
			var av_kind: String = "secret" if RngUtils.chance(srng, sec_chance) else "main"
			var av_cp: Dictionary = _items.cong_phap(srng, av_tier, [av_id], "", {"kind": av_kind, "root": root})
			av_cp["owner_id"] = owner
			_db.add("items", av_cp)

	# 5. Grade-1 repeatable artifact blueprints (strictly grade == 1, craftable, non-unique).
	var bp_count: int = int(prof.get("artifact_blueprint_count", 0))
	var bp_chance: float = float(prof.get("artifact_blueprint_chance", 0.0))
	if bp_count > 0 and bp_chance > 0.0:
		var bp_pool: Array = pools.bp_pool
		if not bp_pool.is_empty():
			for _i in bp_count:
				if RngUtils.chance(srng, bp_chance):
					var bp: Dictionary = _items.artifact_blueprint(str(RngUtils.pick(srng, bp_pool)), 1)
					if not bp.is_empty():
						bp["owner_id"] = owner
						_db.add("items", bp)

	# 6. Starter grade <= 1 formation diagram_manuals (excluding universal starter "truong_xa").
	var dm_count: int = int(prof.get("diagram_manual_count", 0))
	var dm_chance: float = float(prof.get("diagram_manual_chance", 0.0))
	if dm_count > 0 and dm_chance > 0.0:
		var dm_pool: Array = pools.dm_pool
		if not dm_pool.is_empty():
			for _i in dm_count:
				if RngUtils.chance(srng, dm_chance):
					var dm: Dictionary = _items.diagram_manual(str(RngUtils.pick(srng, dm_pool)))
					dm["owner_id"] = owner
					_db.add("items", dm)

	# 7. Common rarity 2-3 talisman_patterns (non-Phù-Bảo, requires_pattern == true).
	var pat_count: int = int(prof.get("talisman_pattern_count", 0))
	var pat_chance: float = float(prof.get("talisman_pattern_chance", 0.0))
	if pat_count > 0 and pat_chance > 0.0:
		var pat_pool: Array = pools.pat_pool
		if not pat_pool.is_empty():
			for _i in pat_count:
				if RngUtils.chance(srng, pat_chance):
					var pick_pat: Dictionary = RngUtils.pick(srng, pat_pool)
					var pat: Dictionary = _items.talisman_pattern(str(pick_pat.id), int(pick_pat.tier_hint), false)
					pat["owner_id"] = owner
					_db.add("items", pat)

	# 8. Rarity 1-2 storage pouches/bags (never r >= 3 rings on ordinary stalls).
	var stor_count: int = int(prof.get("storage_count", 0))
	var stor_chance: float = float(prof.get("storage_chance", 0.0))
	var stor_rarities: Array = []
	for rv in Array(prof.get("storage_rarities", [])):
		var ri: int = int(rv)
		if ri >= 1 and ri <= 2 and not stor_rarities.has(ri):
			stor_rarities.append(ri)
	if stor_count > 0 and stor_chance > 0.0 and not stor_rarities.is_empty():
		for _i in stor_count:
			if RngUtils.chance(srng, stor_chance):
				var st_it: Dictionary = _items.storage(int(RngUtils.pick(srng, stor_rarities)))
				st_it["owner_id"] = owner
				_db.add("items", st_it)

	# 9. Starter T0 beast_egg (rarity <= 2; skips cleanly if beast_families empty).
	var egg_count: int = int(prof.get("beast_egg_count", 0))
	var egg_chance: float = float(prof.get("beast_egg_chance", 0.0))
	var egg_rmax: int = mini(2, int(prof.get("beast_egg_rarity_max", 2)))
	if egg_count > 0 and egg_chance > 0.0 and egg_rmax >= 1:
		var fam_pool: Array = pools.fam_pool
		if not fam_pool.is_empty():
			for _i in egg_count:
				if RngUtils.chance(srng, egg_chance):
					var fid: String = str(RngUtils.pick(srng, fam_pool))
					var er: int = srng.randi_range(1, egg_rmax)
					var egg: Dictionary = _items.beast_egg(fid, er)
					egg["owner_id"] = owner
					_db.add("items", egg)

	# 10. Starter T0 insect_brood (tier == 0; skips cleanly if species empty).
	var brood_count: int = int(prof.get("insect_brood_count", 0))
	var brood_chance: float = float(prof.get("insect_brood_chance", 0.0))
	if brood_count > 0 and brood_chance > 0.0:
		var sp_pool: Array = pools.sp_pool
		if not sp_pool.is_empty():
			for _i in brood_count:
				if RngUtils.chance(srng, brood_chance):
					var sp_id: String = str(RngUtils.pick(srng, sp_pool))
					var brood: Dictionary = _items.insect_brood(sp_id, 0)
					brood["owner_id"] = owner
					_db.add("items", brood)

	place["stock_year"] = year


func _resolve_game_seed(rng: RandomNumberGenerator, game_seed: Variant) -> int:
	if game_seed != null:
		return int(game_seed)
	if _db.has_record("world", "w_meta"):
		var ms: String = str(_db.get_record("world", "w_meta").get("seed", ""))
		if ms != "":
			return int(ms) if ms.is_valid_int() else int(RngUtils.stable_hash(ms))
	if rng != null:
		return int(rng.seed)
	return 0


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
				if cached == hub_id or WorldEconomy.market_of_region(db, db.get_record("regions", str(cp.get("region_id", "")))) == mid:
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
		for rid in (reg_map as Dictionary):
			var r_rec: Dictionary = db.get_record("regions", str(rid))
			for pid_v in Array(r_rec.get("places", [])):
				var p_rec: Dictionary = db.get_record("places", str(pid_v))
				if not p_rec.is_empty() and bool(p_rec.get("market", false)):
					candidates.append(p_rec)
	if candidates.is_empty():
		for p in db.all("places"):
			if not bool(p.get("market", false)):
				continue
			if WorldEconomy.market_of_region(db, db.get_record("regions", str(p.get("region_id", "")))) == mid:
				candidates.append(p)
	for p in candidates:
		var pid: String = str(p.get("id", ""))
		var pw: float = float(w_map.get(str(p.get("kind", "")), 1.0))
		var dist_sq: float = INF
		var tile_v: Variant = p.get("tile", null)
		if tile_v is Array and (tile_v as Array).size() >= 2:
			var dx: float = float((tile_v as Array)[0]) - hx
			var dy: float = float((tile_v as Array)[1]) - hy
			dist_sq = dx * dx + dy * dy
		var better: bool = false
		if best_id == "" or pw > best_w + 1e-9:
			better = true
		elif absf(pw - best_w) <= 1e-9:
			if dist_sq < best_dist_sq - 1e-9:
				better = true
			elif (is_inf(dist_sq) and is_inf(best_dist_sq)) or absf(dist_sq - best_dist_sq) <= 1e-9:
				if pid < best_id:
					better = true
		if better:
			best_id = pid
			best_w = pw
			best_dist_sq = dist_sq
	m["primary_market_place_id"] = best_id
	return best_id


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
	var reg: Dictionary = _db.get_record("regions", str(place.get("region_id", "")))
	var mid: String = WorldEconomy.market_of_region(_db, reg)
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
	var old_herbs: Dictionary = {}   # template_id -> Array[Dictionary]
	var old_mats: Dictionary = {}    # template_id -> Array[Dictionary]
	for old in _db.items_of(owner):
		if bool(old.get("reserved", false)) or bool(old.get("shelf_protected", false)):
			continue
		var okind: String = str(old.get("kind", ""))
		if okind == "herb":
			var otpl: String = str(old.get("template", ""))
			if not old_herbs.has(otpl):
				old_herbs[otpl] = []
			(old_herbs[otpl] as Array).append(old)
		elif okind == "material":
			var otpl_m: String = str(old.get("template", ""))
			if not old_mats.has(otpl_m):
				old_mats[otpl_m] = []
			(old_mats[otpl_m] as Array).append(old)
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var w: Dictionary = cfg.shop.w_place
	var tot_w: float = 0.0
	var used_reg_places: bool = false
	var m_regions: Dictionary = m.get("regions", {})
	for rid in m_regions:
		var r_rec: Dictionary = _db.get_record("regions", str(rid))
		var rp_v: Variant = r_rec.get("places", null)
		if rp_v is Array and not (rp_v as Array).is_empty():
			used_reg_places = true
			for pid_v in (rp_v as Array):
				var p: Dictionary = _db.get_record("places", str(pid_v))
				if not p.is_empty() and bool(p.get("market", false)):
					tot_w += float(w.get(str(p.get("kind", "")), 1.0))
	if not used_reg_places:
		for p in _db.all("places"):
			if bool(p.get("market", false)) and WorldEconomy.market_of_region(_db, _db.get_record("regions", str(p.get("region_id", "")))) == mid:
				tot_w += float(w.get(str(p.get("kind", "")), 1.0))
	var share: float = float(w.get(str(place.get("kind", "")), 1.0)) / maxf(tot_w, 1.0)
	var barred_set: Dictionary = _get_barred_herbs_set()
	var primary_id: String = resolve_primary_market_place(_gd, _db, m)
	var is_primary: bool = (place_id == primary_id)
	var uv_map: Dictionary = TradeGoods.unit_value_map(_gd)
	var herb_max: int = int(cfg.shelf.herb_max)
	var mat_max: int = int(cfg.shelf.material_max)
	var classes_d: Dictionary = m.classes
	var want_herbs: Dictionary = {}   # template_id -> int count
	var want_mats: Dictionary = {}    # template_id -> int qty
	for cid in classes_d:
		var pool: Dictionary = classes_d[cid].pool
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
			if pval < v:   # an unshelved good is not on any shelf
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
	# Reconcile herbs in-place: keep up to desired count at mature age, remove excess/stale, add delta.
	for old_tpl in old_herbs:
		var arr: Array = old_herbs[old_tpl]
		var target_n: int = int(want_herbs.get(old_tpl, 0))
		if target_n <= 0:
			for h_rec in arr:
				_db.remove("items", str(h_rec.id))
		elif arr.size() > target_n:
			for idx in range(target_n, arr.size()):
				_db.remove("items", str(arr[idx].id))
	var add_herbs: Array = []
	for gs in want_herbs:
		var target_n: int = int(want_herbs[gs])
		var kept: int = 0
		if old_herbs.has(gs):
			var arr: Array = old_herbs[gs]
			kept = mini(arr.size(), target_n)
			var h_def_k: Dictionary = _gd.herb(gs)
			var mat_age_k: float = float(h_def_k.get("mature_years", 1))
			for idx in kept:
				var h_old: Dictionary = arr[idx]
				h_old["age"] = mat_age_k
				h_old["plot"] = -1
		if kept < target_n:
			add_herbs.append(gs)
	if not add_herbs.is_empty():
		add_herbs.sort()
		for gs in add_herbs:
			var target_n: int = int(want_herbs[gs])
			var kept: int = mini((old_herbs[gs] as Array).size(), target_n) if old_herbs.has(gs) else 0
			var h_def: Dictionary = _gd.herb(gs)
			var age_val: float = maxf(float(h_def.get("mature_years", 1)), 0.0)
			var h_name: Variant = h_def.get("name", gs)
			var h_el: Variant = h_def.get("element", "")
			var h_els: Array = ItemFactory.herb_elements(h_def)
			var h_rar: int = int(h_def.get("rarity", 1))
			for _i in range(kept, target_n):
				_db.add("items", {
					"kind": "herb", "template": gs, "name": h_name,
					"element": h_el, "elements": h_els.duplicate(), "age": age_val, "rarity": h_rar,
					"owner_id": owner, "plot": -1,
				})
	# Reconcile materials in-place: keep single stack at desired qty, remove stale/duplicate stacks, add missing.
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
			var mt: Dictionary = _items.material(gs_m, int(want_mats[gs_m]))
			mt["owner_id"] = owner
			_db.add("items", mt)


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
			var eid: String = ""
			if entry is Dictionary:
				eid = str((entry as Dictionary).get("item_id", (entry as Dictionary).get("id", "")))
			else:
				eid = str(entry)
			if eid != "" and not out.has(eid):
				out.append(eid)
	elif raw_pouch is Dictionary:
		for k in (raw_pouch as Dictionary).keys():
			var v: Variant = (raw_pouch as Dictionary)[k]
			var eid: String = str((v as Dictionary).get("item_id", (v as Dictionary).get("id", str(k)))) if v is Dictionary else str(k)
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
	if npc.is_empty() or item_id == "":
		return false
	if Array(npc.get("equipped", [])).has(item_id):
		return true
	return talisman_pouch_ids(npc).has(item_id)


## True iff [param item] must be excluded from [param npc]'s Barter/Trade offers and Auction consignment lists
## (`#30` Rule 9 `equipped`/`talisman_pouch`, `#20` Rule 18 `shelf_protected`, bound/reserved/consigned/destroyed).
static func is_npc_offer_blocked(npc: Dictionary, item: Dictionary) -> bool:
	if item.is_empty() or _is_item_destroyed(item):
		return true
	var iid: String = str(item.get("id", ""))
	if iid == "" or is_npc_protected_item(npc, iid):
		return true
	if is_npc_trade_banned(item):
		return true
	if bool(item.get("bound", false)) or bool(item.get("reserved", false)) or bool(item.get("consigned", false)):
		return true
	if str(item.get("auction_id", "")) != "" or str(item.get("consigned_auction_id", "")) != "":
		return true
	if bool(item.get("is_phu_bao", false)) and int(item.get("charges", 0)) <= 0:
		return true
	if str(item.get("kind", "")) == "herb" and int(item.get("plot", -1)) >= 0:
		return true
	return false


## Filters a Tier-2 Barter catalog `{offered, locked, ...}` so `0` `c.equipped`, `0` `c.talisman_pouch`,
## and `0` `shelf_protected: true` items ever appear (`#30` Rule 9, `#20` Rule 5, AC-NB-19).
static func filter_npc_barter_offer(npc: Dictionary, barter_offer: Dictionary) -> Dictionary:
	var out: Dictionary = barter_offer.duplicate()
	var clean_offered: Array = []
	for entry in Array(barter_offer.get("offered", [])):
		if not (entry is Dictionary):
			continue
		var ed: Dictionary = entry as Dictionary
		var eid: String = str(ed.get("id", ed.get("item_id", "")))
		var it: Dictionary = ed.get("item", {}) as Dictionary if ed.get("item", null) is Dictionary else {}
		if is_npc_protected_item(npc, eid) or (not it.is_empty() and is_npc_trade_banned(it)):
			continue
		clean_offered.append(ed)
	var clean_locked: Array = []
	for entry in Array(barter_offer.get("locked", [])):
		if not (entry is Dictionary):
			continue
		var ed: Dictionary = entry as Dictionary
		var eid: String = str(ed.get("id", ed.get("item_id", "")))
		var it: Dictionary = ed.get("item", {}) as Dictionary if ed.get("item", null) is Dictionary else {}
		if is_npc_protected_item(npc, eid) or (not it.is_empty() and is_npc_trade_banned(it)):
			continue
		clean_locked.append(ed)
	out["offered"] = clean_offered
	out["locked"] = clean_locked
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
		if raw_lk is Dictionary:
			var lk: Dictionary = raw_lk as Dictionary
			var it_v: Variant = lk.get("item", null)
			if it_v is Dictionary and not is_npc_offer_blocked(npc, it_v as Dictionary):
				clean_locked.append(lk)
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
		var iid: String = str(it.get("id", ""))
		if nat_id != "" and iid == nat_id:
			continue
		if str(it.get("sect_owner_id", "")) != "":
			continue
		if not MarketAppraisal.is_non_fungible(gd, it):
			continue
		if MarketAppraisal.is_permanent_max_uses_pill(gd, it):
			continue
		out.append(it)
	return out


## Evaluates public-market access at [param place_id] for a player in [param player_sect_id]
## ("" for loose cultivators; market.md Rules 3 & 5, AC-RE-24, AC-MK-08c).
## Returns `{ok, reason, message}` distinguishing `"no_market"`, `"market_closed"`, and `"market_embargoed"`.
## Public markets do NOT refuse negative sect standing (`st <= -30`); controlling-sect members still trade under Embargo.
func market_access_check(place_id: String, player_sect_id: String = "") -> Dictionary:
	var place: Dictionary = _db.get_record("places", place_id)
	if place.is_empty() or not bool(place.get("market", false)):
		return {"ok": false, "reason": "no_market", "message": "There is no market here."}
	if bool(place.get("destroyed", false)) or (place.has("destroyed_year") and place.get("destroyed_year", null) != null):
		return {"ok": false, "reason": "market_closed", "message": "This market has been destroyed."}
	if bool(place.get("closed", false)):
		return {"ok": false, "reason": "market_closed", "message": "This market is closed."}
	var check_sids: Array[String] = []
	var h_sid: String = str(place.get("holder", ""))
	var s_sid: String = str(place.get("sect_id", ""))
	if h_sid != "":
		check_sids.append(h_sid)
	if s_sid != "" and s_sid != h_sid:
		check_sids.append(s_sid)
	if _db.count(WorldEconomy.TABLE) > 0:
		var reg: Dictionary = _db.get_record("regions", str(place.get("region_id", "")))
		var mid: String = WorldEconomy.market_of_region(_db, reg)
		if mid != "":
			var m_rec: Dictionary = _db.get_record(WorldEconomy.TABLE, mid)
			var m_sid: String = str(m_rec.get("sect_id", ""))
			if m_sid != "" and not check_sids.has(m_sid):
				check_sids.append(m_sid)
		elif str(place.get("kind", "")) == "great_seat" and check_sids.is_empty():
			return {"ok": false, "reason": "market_closed", "message": "This market is closed."}
	for sid in check_sids:
		var sect: Dictionary = _db.get_record("sects", sid)
		if sect.is_empty():
			continue
		if str(sect.get("status", "active")) != "active":
			return {"ok": false, "reason": "market_closed", "message": "This market is closed."}
	for sid in check_sids:
		var sect: Dictionary = _db.get_record("sects", sid)
		if sect.is_empty():
			continue
		var openness: int = int(sect.get("dials", {}).get("openness", 2))
		if openness <= 0 and (player_sect_id == "" or player_sect_id != sid):
			return {"ok": false, "reason": "market_embargoed", "message": "This market is embargoed to outsiders."}
	return {"ok": true, "reason": "", "message": ""}


## True iff [param place_id] is an Open, non-destroyed, non-Embargoed market accessible to a player
## belonging to [param player_sect_id] ("" for loose cultivators; market.md Rules 3 & 5, AC-MK-06).
## Zero-allocation fast path for hot callers such as [method check_par_manuals_season].
func is_market_open_to_player(place_id: String, player_sect_id: String = "") -> bool:
	var place: Dictionary = _db.get_record("places", place_id)
	if place.is_empty() or not bool(place.get("market", false)):
		return false
	if bool(place.get("destroyed", false)) or (place.has("destroyed_year") and place.get("destroyed_year", null) != null):
		return false
	if bool(place.get("closed", false)):
		return false
	var h_sid: String = str(place.get("holder", ""))
	if h_sid != "":
		var hs: Dictionary = _db.get_record("sects", h_sid)
		if not hs.is_empty():
			if str(hs.get("status", "active")) != "active":
				return false
			if int(hs.get("dials", {}).get("openness", 2)) <= 0 and (player_sect_id == "" or player_sect_id != h_sid):
				return false
	var s_sid: String = str(place.get("sect_id", ""))
	if s_sid != "" and s_sid != h_sid:
		var ss: Dictionary = _db.get_record("sects", s_sid)
		if not ss.is_empty():
			if str(ss.get("status", "active")) != "active":
				return false
			if int(ss.get("dials", {}).get("openness", 2)) <= 0 and (player_sect_id == "" or player_sect_id != s_sid):
				return false
	if _db.count(WorldEconomy.TABLE) > 0:
		var reg: Dictionary = _db.get_record("regions", str(place.get("region_id", "")))
		var mid: String = WorldEconomy.market_of_region(_db, reg)
		if mid != "":
			var m_sid: String = str(_db.get_record(WorldEconomy.TABLE, mid).get("sect_id", ""))
			if m_sid != "" and m_sid != h_sid and m_sid != s_sid:
				var ms: Dictionary = _db.get_record("sects", m_sid)
				if not ms.is_empty():
					if str(ms.get("status", "active")) != "active":
						return false
					if int(ms.get("dials", {}).get("openness", 2)) <= 0 and (player_sect_id == "" or player_sect_id != m_sid):
						return false
		elif str(place.get("kind", "")) == "great_seat" and h_sid == "" and s_sid == "":
			return false
	return true


## Rule 18 (cong-phap.md Rule 18, market.md Rule 5, AC-MK-06): deterministically places all 15
## par-tier single-element main cultivation manuals (CF/NS/DT × 5 elements) at matching-element
## Open `great_seat`s (lexicographic Open fallback, or [param fallback_place_id] off-continent)
## with `shelf_protected: true` and `reserved: false`, tracked in `w_meta["par_manual_ids"]`
## (or `w_par_manuals` when no `w_meta` exists off-continent). Idempotent: never duplicates any
## non-destroyed manual still present in `WorldDB`. Returns the `par_manual_ids` dictionary.
func stock_guaranteed(fallback_place_id: String = "") -> Dictionary:
	var par_ids: Dictionary = _get_par_manual_ids()
	var missing: Array = []   # [[r, par, e, key], ...]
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

	# Resolve has_great_seats and all 5 elements' par seats in ONE pass over db.all("places").
	var has_great_seats: bool = false
	var primary_by_el: Dictionary = {}
	var secondary_by_el: Dictionary = {}
	var w_map: Dictionary = _gd.file(WorldEconomy.FILE).get("shop", {}).get("w_place", {})
	var best_fallback_id: String = ""
	var best_fallback_rank: int = -1
	var best_fallback_w: float = -1.0
	for p in _db.all("places"):
		var pkind: String = str(p.get("kind", ""))
		if not has_great_seats and pkind == "great_seat" and bool(p.get("market", false)):
			has_great_seats = true
		var pid: String = str(p.get("id", ""))
		if not is_market_open_to_player(pid, ""):
			continue
		if pkind == "great_seat":
			var sid: String = str(p.get("sect_id", p.get("holder", "")))
			var sect: Dictionary = _db.get_record("sects", sid) if sid != "" else {}
			var els: Array = _sect_element_list(sect)
			if not els.is_empty():
				var e0: String = str(els[0])
				var pa: Variant = primary_by_el.get(e0)
				if pa == null:
					primary_by_el[e0] = [pid]
				else:
					(pa as Array).append(pid)
				for ei in range(1, els.size()):
					var ek: String = str(els[ei])
					var sa: Variant = secondary_by_el.get(ek)
					if sa == null:
						secondary_by_el[ek] = [pid]
					else:
						(sa as Array).append(pid)
		var rank: int = 2 if pkind == "great_seat" else (1 if pkind == "city" else 0)
		var pw: float = float(w_map.get(pkind, 1.0))
		var better: bool = false
		if best_fallback_id == "" or rank > best_fallback_rank:
			better = true
		elif rank == best_fallback_rank:
			if pw > best_fallback_w + 1e-9:
				better = true
			elif absf(pw - best_fallback_w) <= 1e-9 and pid < best_fallback_id:
				better = true
		if better:
			best_fallback_id = pid
			best_fallback_rank = rank
			best_fallback_w = pw

	var seat_by_el: Dictionary = {}
	for e_v in el_cycle:
		var e: String = str(e_v)
		var ph: Variant = primary_by_el.get(e)
		if ph is Array and not (ph as Array).is_empty():
			(ph as Array).sort()
			seat_by_el[e] = str((ph as Array)[0])
		else:
			var sh_v: Variant = secondary_by_el.get(e)
			if sh_v is Array and not (sh_v as Array).is_empty():
				(sh_v as Array).sort()
				seat_by_el[e] = str((sh_v as Array)[0])
			else:
				seat_by_el[e] = best_fallback_id
	var fallback_open: bool = fallback_place_id != "" and is_market_open_to_player(fallback_place_id, "")

	for item_spec in missing:
		var par: int = int(item_spec[1])
		var e: String = str(item_spec[2])
		var key: String = str(item_spec[3])
		var chosen_seat: String = str(seat_by_el.get(e, best_fallback_id))
		var dest_id: String = chosen_seat if has_great_seats else ""
		if dest_id == "" and fallback_open:
			dest_id = fallback_place_id
		if dest_id == "":
			dest_id = chosen_seat
		if dest_id == "":
			continue
		var m: Dictionary = _par_manual(par, e)
		if m.is_empty():
			continue
		m["shelf_protected"] = true
		m["reserved"] = false
		m["par_key"] = key
		m["owner_id"] = owner_of(dest_id)
		var mid: String = _db.add("items", m)
		par_ids[key] = mid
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
	year: int,
	season: int,
	player_sect_id: String = "",
	start_region_id: String = ""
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
			var r: int = int(parts[0])
			var e: String = parts[1]
			var par: int = CongPhap.par_tier(_gd, r)
			var dest_id: String = _choose_par_seat(e, player_sect_id)
			if dest_id == "":
				dest_id = _find_relocation_market({}, start_region_id, player_sect_id)
			if dest_id == "":
				continue
			var rep: Dictionary = _par_manual(par, e)
			if rep.is_empty():
				continue
			rep["shelf_protected"] = true
			rep["reserved"] = false
			rep["par_key"] = key
			rep["owner_id"] = owner_of(dest_id)
			var new_id: String = _db.add("items", rep)
			if not changed:
				par_ids = par_ids_live.duplicate()
				changed = true
			par_ids[key] = new_id
			var dest_name: String = str(_db.get_record("places", dest_id).get("name", dest_id))
			news.append(_log_par_news(year, season, "par_manual_restocked", str(rep.get("name", key)), dest_id, dest_name, new_id))
			continue
		if not bool(item.get("shelf_protected", false)):
			continue
		var cur_owner: String = str(item.get("owner_id", ""))
		if not cur_owner.begins_with("market:"):
			continue
		var cur_pid: String = cur_owner.substr(7)
		if is_market_open_to_player(cur_pid, player_sect_id):
			continue
		var from_place: Dictionary = _db.get_record("places", cur_pid)
		var dest_id: String = _find_relocation_market(from_place, start_region_id, player_sect_id, cur_pid)
		if dest_id == "" or dest_id == cur_pid:
			continue
		_db.set_owner(item, owner_of(dest_id))
		var dest_name: String = str(_db.get_record("places", dest_id).get("name", dest_id))
		news.append(_log_par_news(year, season, "par_manual_relocated", str(item.get("name", key)), dest_id, dest_name, iid, cur_pid))
	if changed:
		_save_par_manual_ids(par_ids)
	return news


func _peek_par_manual_ids() -> Dictionary:
	if _db.has_record("world", "w_meta"):
		var raw: Variant = _db.get_record("world", "w_meta").get("par_manual_ids", null)
		return raw as Dictionary if raw is Dictionary else {}
	if _db.has_record("world", "w_par_manuals"):
		var raw2: Variant = _db.get_record("world", "w_par_manuals").get("par_manual_ids", null)
		return raw2 as Dictionary if raw2 is Dictionary else {}
	return {}


func _get_par_manual_ids() -> Dictionary:
	if _db.has_record("world", "w_meta"):
		var raw: Variant = _db.get_record("world", "w_meta").get("par_manual_ids", null)
		return (raw as Dictionary).duplicate() if raw is Dictionary else {}
	if _db.has_record("world", "w_par_manuals"):
		var raw2: Variant = _db.get_record("world", "w_par_manuals").get("par_manual_ids", null)
		return (raw2 as Dictionary).duplicate() if raw2 is Dictionary else {}
	return {}


func _save_par_manual_ids(par_ids: Dictionary) -> void:
	if _db.has_record("world", "w_meta"):
		_db.get_record("world", "w_meta")["par_manual_ids"] = par_ids.duplicate()
	else:
		_db.put("world", {"id": "w_par_manuals", "par_manual_ids": par_ids.duplicate()})


static func _is_item_destroyed(item: Dictionary) -> bool:
	if item.is_empty():
		return true
	if not item.has("destroyed_year"):
		return false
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
	var best_fallback_id: String = ""
	var best_fallback_rank: int = -1
	var best_fallback_w: float = -1.0
	for p in _db.all("places"):
		var pid: String = str(p.get("id", ""))
		if not is_market_open_to_player(pid, player_sect_id):
			continue
		var pkind: String = str(p.get("kind", ""))
		if pkind == "great_seat":
			var sid: String = str(p.get("sect_id", p.get("holder", "")))
			var sect: Dictionary = _db.get_record("sects", sid) if sid != "" else {}
			var els: Array = _sect_element_list(sect)
			if not els.is_empty() and str(els[0]) == element:
				primary_hits.append(pid)
			elif els.has(element):
				secondary_hits.append(pid)
		var rank: int = 2 if pkind == "great_seat" else (1 if pkind == "city" else 0)
		var pw: float = float(w_map.get(pkind, 1.0))
		var better: bool = false
		if best_fallback_id == "" or rank > best_fallback_rank:
			better = true
		elif rank == best_fallback_rank:
			if pw > best_fallback_w + 1e-9:
				better = true
			elif absf(pw - best_fallback_w) <= 1e-9 and pid < best_fallback_id:
				better = true
		if better:
			best_fallback_id = pid
			best_fallback_rank = rank
			best_fallback_w = pw
	if not primary_hits.is_empty():
		primary_hits.sort()
		return primary_hits[0]
	if not secondary_hits.is_empty():
		secondary_hits.sort()
		return secondary_hits[0]
	return best_fallback_id


func _find_relocation_market(
	from_place: Dictionary,
	start_region_id: String,
	player_sect_id: String,
	exclude_place_id: String = ""
) -> String:
	var w_map: Dictionary = _gd.file(WorldEconomy.FILE).get("shop", {}).get("w_place", {})
	var has_origin: bool = false
	var ox: float = 0.0
	var oy: float = 0.0
	var ft_v: Variant = from_place.get("tile", null)
	if ft_v is Array and (ft_v as Array).size() >= 2:
		ox = float((ft_v as Array)[0])
		oy = float((ft_v as Array)[1])
		has_origin = true
	elif start_region_id != "":
		var sr: Dictionary = _db.get_record("regions", start_region_id)
		var ct_v: Variant = sr.get("centre_tile", null)
		if ct_v is Array and (ct_v as Array).size() >= 2:
			ox = float((ct_v as Array)[0])
			oy = float((ct_v as Array)[1])
			has_origin = true
	var best_prov_id: String = ""
	var best_prov_dist: float = INF
	var best_prov_w: float = -1.0
	var best_any_id: String = ""
	var best_any_dist: float = INF
	var best_any_w: float = -1.0
	for p in _db.all("places"):
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == exclude_place_id:
			continue
		if not is_market_open_to_player(pid, player_sect_id):
			continue
		var pw: float = float(w_map.get(str(p.get("kind", "")), 1.0))
		var dist_sq: float = INF
		if has_origin:
			var pt_v: Variant = p.get("tile", null)
			if pt_v is Array and (pt_v as Array).size() >= 2:
				var dx: float = float((pt_v as Array)[0]) - ox
				var dy: float = float((pt_v as Array)[1]) - oy
				dist_sq = dx * dx + dy * dy
		var in_start: bool = start_region_id != "" and str(p.get("region_id", "")) == start_region_id
		if in_start:
			var b_prov: bool = false
			if best_prov_id == "" or dist_sq < best_prov_dist - 1e-9:
				b_prov = true
			elif (is_inf(dist_sq) and is_inf(best_prov_dist)) or absf(dist_sq - best_prov_dist) <= 1e-9:
				if pw > best_prov_w + 1e-9 or (absf(pw - best_prov_w) <= 1e-9 and pid < best_prov_id):
					b_prov = true
			if b_prov:
				best_prov_id = pid
				best_prov_dist = dist_sq
				best_prov_w = pw
		var b_any: bool = false
		if best_any_id == "" or dist_sq < best_any_dist - 1e-9:
			b_any = true
		elif (is_inf(dist_sq) and is_inf(best_any_dist)) or absf(dist_sq - best_any_dist) <= 1e-9:
			if pw > best_any_w + 1e-9 or (absf(pw - best_any_w) <= 1e-9 and pid < best_any_id):
				b_any = true
		if b_any:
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
	var text: String = "The par manual %s has been moved to the open market at %s." % [manual_name, dest_place_name]
	if kind == "par_manual_restocked":
		text = "A replacement copy of %s has appeared at the open market at %s." % [manual_name, dest_place_name]
	return _db.add("events", {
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
	})


func _par_manual(par: int, element: String) -> Dictionary:
	for t in _gd.cong_phap_file().get("templates", []):
		if int(t.tier) == par and t.tech_kind == "main" and t.names == [element]:
			return _items.manual_from_template(t)
	var m: Dictionary = _items.cong_phap(_rng_for(par, element), par, [element])
	m["tech_id"] = "par_%d_%s" % [par, element]
	return m


func _rng_for(par: int, element: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = RngUtils.stable_hash("%d:%s" % [par, element])
	return r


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
	if c.natal_item_id != "":
		return c.natal_item_id == item_id
	return c.nurtured_id != "" and c.nurtured_id == item_id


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
			return {"ok": false, "reason": str(acc.reason), "code": str(acc.reason), "message": str(acc.message), "item": {}}
	if _db.has_record("people", item_id) and bool(_db.get_record("people", item_id).get("is_beast", false)):
		return {"ok": false, "reason": "living_companion", "code": "living_companion", "message": "Living spirit beasts cannot be traded at markets.", "item": {}}
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty():
		for col in c.insect_colonies:
			if col is Dictionary and str((col as Dictionary).get("id", "")) == item_id:
				return {"ok": false, "reason": "living_companion", "code": "living_companion", "message": "Living spirit insect colonies cannot be traded at markets.", "item": {}}
		return {"ok": false, "reason": "not_owned", "code": "not_owned", "message": "You do not own %s." % item_id, "item": {}}
	var ikind: String = str(item.get("kind", ""))
	if bool(item.get("is_beast", false)) or ikind in ["spirit_beast", "beast", "insect_colony", "colony"]:
		return {"ok": false, "reason": "living_companion", "code": "living_companion", "message": "Living companions cannot be traded at markets.", "item": item}
	if bool(item.get("consigned", false)) or str(item.get("owner_id", "")).begins_with("auction:"):
		return {"ok": false, "reason": "consigned_item", "code": "consigned_item", "message": "Consigned to an upcoming Auction — cancel consignment first.", "item": item}
	if str(item.get("owner_id", "")) != c.id:
		return {"ok": false, "reason": "not_owned", "code": "not_owned", "message": "You do not own %s." % item_id, "item": item}
	var iname: String = str(item.get("name", item_id))
	if c.equipped.has(item_id):
		return {"ok": false, "reason": "equipped_item", "code": "equipped_item", "message": "Unequip %s first." % iname, "item": item}
	if not c.is_player:
		if is_npc_trade_banned(item):
			return {"ok": false, "reason": "npc_trade_banned", "code": "npc_trade_banned", "message": "NPCs cannot trade shelf-protected Rule 18 par manuals.", "item": item}
		var npc_rec: Dictionary = _db.get_record("people", c.id)
		if is_npc_protected_item(npc_rec, item_id):
			return {"ok": false, "reason": "npc_equipped_item", "code": "npc_equipped_item", "message": "NPCs will not trade equipped or talisman-pouch items (#30 Rule 9).", "item": item}
	if ikind == "herb" and int(item.get("plot", -1)) >= 0:
		return {"ok": false, "reason": "planted_herb", "code": "planted_herb", "message": "Harvest %s before selling it." % iname, "item": item}
	if bool(item.get("bound", false)):
		return {"ok": false, "reason": "bound_item", "code": "bound_item", "message": "Bound — cannot be sold or traded; use Discard in Inventory to remove.", "item": item}
	if bool(item.get("reserved", false)):
		return {"ok": false, "reason": "reserved_item", "code": "reserved_item", "message": "Reserved for active crafting — cancel the job first.", "item": item}
	if bool(item.get("is_phu_bao", false)) and int(item.get("charges", 0)) <= 0:
		return {"ok": false, "reason": "spent_phu_bao", "code": "spent_phu_bao", "message": "Spent Phù Bảo has no remaining charges to sell.", "item": item}
	if require_market and is_forbidden_manual_here(item, place_id):
		return {"ok": false, "reason": "forbidden_sect_manual", "code": "forbidden_sect_manual", "message": "Forbidden sect manual — traders here refuse to touch it.", "item": item}
	var is_nat: bool = is_natal_item(c, item_id)
	return {
		"ok": true,
		"reason": "",
		"code": "",
		"message": "",
		"item": item,
		"is_natal": is_nat,
		"natal_seasons": c.natal_seasons if is_nat else 0,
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
		return {"ok": false, "reason": "not_owned", "code": "not_owned", "message": "That item is no longer available.", "item": it}
	if is_npc_trade_banned(it):
		return {"ok": false, "reason": "npc_trade_banned", "code": "npc_trade_banned", "message": "Shelf-protected Rule 18 par manuals cannot be given or traded to NPCs.", "item": it}
	if bool(it.get("quest_token", false)) or bool(it.get("is_quest_item", false)) or str(it.get("quest_id", "")) != "":
		return {"ok": false, "reason": "quest_token", "code": "quest_token", "message": "Quest tokens cannot be given or traded to NPCs.", "item": it}
	if c != null and str(c.slotted_phu_bao.get("item_id", "")) == item_id:
		return {"ok": false, "reason": "slotted_phu_bao", "code": "slotted_phu_bao", "message": "Unequip slotted Phù Bảo before giving or trading it.", "item": it}
	return vchk


## Effective Presence (`mi_luc`) read exclusively through [param sheet] (ADR-0013).
func _mi_luc_of(c: Character, sheet: StatSheet) -> float:
	if sheet != null:
		return sheet.effective("mi_luc", c)
	return float(c.base_stat("mi_luc")) if c != null else 50.0


## Clamped Mị lực price offset `ch ∈ [-0.20, +0.20]` (market.md Formula F1, both on- and off-continent).
func _charm(c: Character, sheet: StatSheet) -> float:
	return EconomyRules.charm_offset(_gd.file(WorldEconomy.FILE), _mi_luc_of(c, sheet))


## Live sect standing `st ∈ [-100, 100]` for [param place] from WorldDB `"standing"` table:
## reads `place.holder` (or `place.sect_id`) if held by an active sect, else `m.sect_id` (0.0 off-continent; market.md Rule 6).
func _standing_for(c: Character, place: Dictionary, ctx: Dictionary) -> float:
	if c == null or ctx.is_empty():
		return 0.0
	var sid: String = ""
	for pk in ["holder", "sect_id"]:
		var cand: String = str(place.get(pk, ""))
		if cand != "":
			var srec: Dictionary = _db.get_record("sects", cand)
			if not srec.is_empty() and str(srec.get("status", "active")) == "active":
				sid = cand
				break
	if sid == "":
		var m: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.get("market", "")))
		var msid: String = str(m.get("sect_id", ""))
		if msid != "":
			var msrec: Dictionary = _db.get_record("sects", msid)
			if not msrec.is_empty() and str(msrec.get("status", "active")) == "active":
				sid = msid
	if sid == "":
		return 0.0
	return clampf(SectMembers.new(_gd, _db).standing(sid, c.id), -100.0, 100.0)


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
		"pill", "talisman", "artifact":   # Trade Goods rule 11: a crafted class by its tier (a pill by its recipe)
			var cc: String = CraftEconomy.class_of_item(_gd, item, float(_items.value_of(item)))
			if cc != "":
				return {"raw": false, "k": cc, "good": ""}
	return {"raw": false, "k": "", "good": ""}


# The place an item is offered at: its shop for stock, else [param place_id].
func _place_for(item: Dictionary, place_id: String) -> Dictionary:
	var owner: String = str(item.get("owner_id", ""))
	if owner.begins_with("market:"):
		return _db.get_record("places", owner.substr(7))
	return _db.get_record("places", place_id)


# Formula G's inputs at [param place] for [param item]: its local price, raw or finished, the place's kind, the
# market and region. {} when the place has no market price (no continent markets, or a region no great sect holds).
func _shop_ctx(item: Dictionary, place: Dictionary) -> Dictionary:
	if place.is_empty() or _db.count(WorldEconomy.TABLE) == 0:
		return {}
	var region: Dictionary = _db.get_record("regions", str(place.get("region_id", "")))
	var mid: String = WorldEconomy.market_of_region(_db, region)
	if mid == "":
		return {}
	var ic: Dictionary = item_class(item)
	var p_loc: float = 1.0
	var sf: float = 1.0
	if bool(ic.raw):
		p_loc = WorldEconomy.local_price(_db, str(region.id), str(ic.k))
		sf = WorldEconomy.scarcity_factor(_gd, _db, mid, str(ic.good))   # Trade Goods Formula D
	elif str(ic.k) != "":   # a crafted class: its price, held within loc_band_fin of the market's (Formula G)
		p_loc = WorldEconomy.local_price(_db, str(region.id), str(ic.k))
	return {"raw": bool(ic.raw), "k": str(ic.k), "good": str(ic.good), "p_loc": p_loc, "sf": sf, "kind": str(place.get("kind", "")),
		"market": mid, "region": str(region.id), "place": str(place.id)}


# True iff Formula G slippage applies to [param ctx]: always for raw classes, and for crafted classes ONLY when
# present in `m.crafted` (missing-key guard R2-B12 for Tier-0 `"artifact1"`).
func _has_slip_class(ctx: Dictionary) -> bool:
	var k: String = str(ctx.get("k", ""))
	if k == "":
		return false
	if bool(ctx.get("raw", false)):
		return true
	var m: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.get("market", "")))
	var crafted: Variant = m.get("crafted", null)
	return crafted is Dictionary and (crafted as Dictionary).has(k)


## Price to buy one unit (Formula G + Market F1). On-continent raw goods ignore charm/standing/F1;
## `linh_thach_khoang` stays fixed 9 everywhere; Tier-1 finished goods apply clamped charm, live sect standing,
## and `#40` `buy_price_pct` bounded by `f_buy_floor = 0.56` (`min_buy = 0.84x`).
func buy_price(c: Character, sheet: StatSheet, item: Dictionary, place_id: String = "") -> int:
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	if is_linh_thach_khoang(item):
		return int(cfg.shop.get("linh_thach_khoang_buy", 9))
	var place: Dictionary = _place_for(item, place_id if place_id != "" else (c.location_id if c != null else ""))
	var ctx := _shop_ctx(item, place)
	var v: float = float(_items.value_of(item))
	var mi: float = _mi_luc_of(c, sheet)
	var b_pct: float = sheet.total("buy_price_pct") if sheet != null else 0.0
	var vip: Dictionary = GreatProjects.market_vip_terms(_gd, _db, c, place)
	var bm_ov: float = float(vip.bm_eff) if bool(vip.active) else -1.0
	if not ctx.is_empty():
		var st: float = 0.0 if bool(ctx.raw) else _standing_for(c, place, ctx)
		return EconomyRules.buy_price(cfg, v, float(ctx.p_loc), bool(ctx.raw), str(ctx.kind), mi, st, float(ctx.sf), b_pct, bm_ov)
	return EconomyRules.buy_price(cfg, v, 1.0, false, "", mi, 0.0, 1.0, b_pct, bm_ov)


## Structured [Breakdown] for buying one unit of [param item] at [param place_id] (ADR-0013, market.md F1).
func buy_price_breakdown(c: Character, sheet: StatSheet, item: Dictionary, place_id: String = "") -> Breakdown:
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var sh: Dictionary = cfg.shop
	var b := Breakdown.new("Buy price")
	if is_linh_thach_khoang(item):
		b.base("Linh Thạch Khoáng (fixed)", float(int(sh.get("linh_thach_khoang_buy", 9))))
		return b
	var place: Dictionary = _place_for(item, place_id if place_id != "" else (c.location_id if c != null else ""))
	var ctx := _shop_ctx(item, place)
	var v: float = float(_items.value_of(item))
	b.base("Base value", v)
	var on_cont: bool = not ctx.is_empty()
	var is_raw: bool = on_cont and bool(ctx.raw)
	if on_cont:
		var p_loc: float = float(ctx.p_loc)
		if absf(p_loc - 1.0) > 1e-9:
			b.mul("Local price", p_loc)
		var sf: float = float(ctx.sf)
		if absf(sf - 1.0) > 1e-9:
			b.mul("Scarcity", sf)
	if is_raw:
		b.mul("Raw bulk spread", float(sh.bm_raw))
	else:
		var pre_markup: float = b.total
		var vip: Dictionary = GreatProjects.market_vip_terms(_gd, _db, c, place)
		var bm_base_f: float = float(sh.bm_fin)
		var bm_use_f: float = float(vip.bm_eff) if bool(vip.active) else bm_base_f
		if bool(vip.active):
			b.mul("%s buy markup" % str(vip.label), bm_use_f)
		else:
			b.mul("Retail buy markup", bm_base_f)
		var mi: float = _mi_luc_of(c, sheet)
		var ch: float = EconomyRules.charm_offset(cfg, mi)
		if absf(ch) > 1e-9:
			b.mul("Presence (Mị lực)", 1.0 - ch)
		var st: float = _standing_for(c, place, ctx) if on_cont else 0.0
		var stp: float = 1.0 - float(sh.get("st_buy_step", 0.002)) * clampf(st, -100.0, 100.0)
		if absf(stp - 1.0) > 1e-9:
			b.mul("Sect standing", stp)
		var b_pct: float = sheet.total("buy_price_pct") if sheet != null else 0.0
		var mb: float = EconomyRules.m_buy_factor(cfg, b_pct)
		if absf(mb - 1.0) > 1e-9:
			b.mul("Buy price modifier", mb)
		var u_floor_ratio: float = bm_base_f * float(sh.get("f_buy_floor", 0.56))
		b.clamp_to(pre_markup * u_floor_ratio, INF, "Floored at 0.84× min retail ratio", "floor")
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
	var place: Dictionary = _place_for(item, place_id if place_id != "" else (c.location_id if c != null else ""))
	var ctx := _shop_ctx(item, place)
	var v: float = float(_items.value_of(item))
	var mi: float = _mi_luc_of(c, sheet)
	var s_pct: float = sheet.total("sell_price_pct") if sheet != null else 0.0
	if not ctx.is_empty():
		var sl: float = 1.0
		if _has_slip_class(ctx):
			var vip_s: Dictionary = GreatProjects.market_vip_terms(_gd, _db, c, place)
			var dp_eff: float = _place_demand(ctx) * (float(vip_s.dp_mult) if bool(vip_s.active) else 1.0)
			sl = EconomyRules.slip(cfg, WorldEconomy.kind_of_class(str(ctx.k)), _sold_here(ctx), v, dp_eff)
		var st: float = 0.0 if bool(ctx.raw) else _standing_for(c, place, ctx)
		return EconomyRules.sell_price(cfg, v, float(ctx.p_loc), bool(ctx.raw), str(ctx.kind), mi, st, float(ctx.sf), _tar_in(item, ctx), sl, s_pct)
	return EconomyRules.sell_price(cfg, v, 1.0, false, "", mi, 0.0, 1.0, 0.0, 1.0, s_pct)


## Structured [Breakdown] for selling one unit of [param item] at [param place_id] (ADR-0013, market.md F1).
## Appends `"Capped at 0.792× max retail ratio"` whenever `f_sell_ceil` (`1.32`) binds.
func sell_price_breakdown(
	c: Character,
	sheet: StatSheet,
	item: Dictionary,
	place_id: String = "",
	q_sold_override: float = -1.0
) -> Breakdown:
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var sh: Dictionary = cfg.shop
	var b := Breakdown.new("Sell price")
	if is_linh_thach_khoang(item):
		b.base("Linh Thạch Khoáng (fixed)", float(int(sh.get("linh_thach_khoang_sell", 7))))
		return b
	var place: Dictionary = _place_for(item, place_id if place_id != "" else (c.location_id if c != null else ""))
	var ctx := _shop_ctx(item, place)
	var v: float = float(_items.value_of(item))
	b.base("Base value", v)
	var on_cont: bool = not ctx.is_empty()
	var is_raw: bool = on_cont and bool(ctx.raw)
	if on_cont:
		var p_loc: float = float(ctx.p_loc)
		if absf(p_loc - 1.0) > 1e-9:
			b.mul("Local price", p_loc)
		var sf: float = float(ctx.sf)
		if absf(sf - 1.0) > 1e-9:
			b.mul("Scarcity", sf)
	if is_raw:
		b.mul("Raw bulk spread", float(sh.sr_raw))
	else:
		b.mul("Retail sell ratio", float(sh.sr_fin))
		var pre_mod: float = b.total
		var mi: float = _mi_luc_of(c, sheet)
		var ch: float = EconomyRules.charm_offset(cfg, mi)
		if absf(ch) > 1e-9:
			b.mul("Presence (Mị lực)", 1.0 + ch)
		var st: float = _standing_for(c, place, ctx) if on_cont else 0.0
		var sts: float = 1.0 + float(sh.get("st_sell_step", 0.001)) * clampf(st, -100.0, 100.0)
		if absf(sts - 1.0) > 1e-9:
			b.mul("Sect standing", sts)
		var s_pct: float = sheet.total("sell_price_pct") if sheet != null else 0.0
		var ms: float = EconomyRules.m_sell_factor(cfg, s_pct)
		if absf(ms - 1.0) > 1e-9:
			b.mul("Sell price modifier", ms)
		var f_ceil: float = float(sh.get("f_sell_ceil", 1.32))
		var raw_mod: float = (1.0 + ch) * sts * ms
		var cap_target: float = pre_mod * f_ceil
		var steps_before: int = b.steps.size()
		b.clamp_to(-INF, cap_target, "Capped at 0.792× max retail ratio", "ceil")
		if raw_mod > f_ceil + 1e-6 and b.steps.size() == steps_before:
			b.total = cap_target
			b.steps.append({
				"label": "Capped at 0.792× max retail ratio",
				"op": "clamp",
				"value": cap_target,
				"after": cap_target,
				"lo": -INF,
				"hi": cap_target,
				"bound_kind": "ceil",
				"clamped_side": "ceil",
			})
	if on_cont:
		var mg: float = float(sh.mg_sell.get(str(ctx.kind), 1.0))
		if absf(mg - 1.0) > 1e-9:
			b.mul("Settlement margin", mg)
		var tar: float = _tar_in(item, ctx)
		if tar > 1e-9:
			b.mul("Import tariff", 1.0 - tar)
		if _has_slip_class(ctx):
			var q_use: float = q_sold_override if q_sold_override >= 0.0 else _sold_here(ctx)
			var vip_sb: Dictionary = GreatProjects.market_vip_terms(_gd, _db, c, place)
			var dp_eff_sb: float = _place_demand(ctx) * (float(vip_sb.dp_mult) if bool(vip_sb.active) else 1.0)
			var sl: float = EconomyRules.slip(cfg, WorldEconomy.kind_of_class(str(ctx.k)), q_use, v, dp_eff_sb)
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
	var place: Dictionary = _place_for(item, place_id if place_id != "" else (c.location_id if c != null else ""))
	var ctx := _shop_ctx(item, place)
	if not ctx.is_empty() and bool(ctx.raw):
		return {"buy": base_b, "sell": base_s, "exempt": true, "buy_floor": base_b, "sell_ceil": base_s}
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var v: float = float(_items.value_of(item))
	var p_loc: float = float(ctx.p_loc) if not ctx.is_empty() else 1.0
	var sf: float = float(ctx.sf) if not ctx.is_empty() else 1.0
	var pkind: String = str(ctx.kind) if not ctx.is_empty() else ""
	var tar: float = _tar_in(item, ctx) if not ctx.is_empty() else 0.0
	var sl: float = 1.0
	if not ctx.is_empty() and _has_slip_class(ctx):
		var vip_nt: Dictionary = GreatProjects.market_vip_terms(_gd, _db, c, place)
		var dp_eff_nt: float = _place_demand(ctx) * (float(vip_nt.dp_mult) if bool(vip_nt.active) else 1.0)
		sl = EconomyRules.slip(cfg, WorldEconomy.kind_of_class(str(ctx.k)), _sold_here(ctx), v, dp_eff_nt)
	var buy_floor: int = EconomyRules.buy_price_floor_universal(cfg, v, p_loc, pkind, sf)
	var sell_ceil: int = EconomyRules.sell_price_ceil_universal(cfg, v, p_loc, pkind, sf, tar, sl)
	var hp: Dictionary = InteractionRules.haggle_prices(_gd, base_b, base_s, haggled, buy_floor, sell_ceil, false)
	return {"buy": int(hp.buy), "sell": int(hp.sell), "exempt": false, "buy_floor": buy_floor, "sell_ceil": sell_ceil}


# Formula G's tar_in: an item from another market pays this market's import tariff when sold here (rule 16; its
# origin_market is set when a shop sells it, when it is gathered or harvested). 0 for an untagged item or one from here.
func _tar_in(item: Dictionary, ctx: Dictionary) -> float:
	var origin: String = str(item.get("origin_market", ""))
	if origin == "" or origin == str(ctx.market):
		return 0.0
	var sect: Dictionary = _db.get_record("sects", str(_db.get_record(WorldEconomy.TABLE, str(ctx.market)).get("sect_id", "")))
	return EconomyRules.tariff(_gd.file(WorldEconomy.FILE), int(sect.get("dials", {}).get("openness", 2)))


# Formula G's q_sold: base value of the class the player sold at this place this season.
func _sold_here(ctx: Dictionary) -> float:
	var m: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
	return float(m.get("player", {}).get("sold_at", {}).get(str(ctx.place), {}).get(str(ctx.k), 0.0))


# Helper computing a place's share `max(1.0, base_demand * w_p / max(1.0, sum_w_region))`.
func _place_demand_from_base(region_id: String, place_kind: String, base_d: float) -> float:
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var w: Dictionary = cfg.shop.w_place
	var w_p: float = float(w.get(place_kind, 1.0))
	var tot: float = 0.0
	for pid in _db.get_record("regions", region_id).get("places", []):
		var pr: Dictionary = _db.get_record("places", str(pid))
		if pr.is_empty():
			continue
		var pk: String = str(pr.get("kind", ""))
		if bool(pr.get("market", false)) or w.has(pk):
			tot += float(w.get(pk, 1.0))
	if tot <= 0.0:
		tot = w_p
	return maxf(1.0, base_d * w_p / maxf(1.0, tot))


# Formula G's Dp: the place's share of demand for raw (`m.regions[r].d_r[k]`) or crafted
# (`max(m.crafted[k].d, m.crafted[k].d_min)`, AC-TG-46) classes by settlement weight.
# Unknown place.kind weights normalize to 1.0 on market places (matching restock_raw, market.md Rule 4).
func _place_demand(ctx: Dictionary) -> float:
	var m: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
	var k: String = str(ctx.get("k", ""))
	var base_d: float = 0.0
	var is_raw: bool = bool(ctx.raw) if ctx.has("raw") else m.get("regions", {}).get(str(ctx.region), {}).get("d_r", {}).has(k)
	if is_raw:
		base_d = float(m.get("regions", {}).get(str(ctx.region), {}).get("d_r", {}).get(k, 0.0))
	elif k != "":
		var cr_map: Variant = m.get("crafted", null)
		if cr_map is Dictionary and (cr_map as Dictionary).has(k):
			var cr: Dictionary = (cr_map as Dictionary)[k] as Dictionary
			base_d = maxf(float(cr.get("d", 0.0)), float(cr.get("d_min", 0.0)))
	return _place_demand_from_base(str(ctx.region), str(ctx.kind), base_d)


# The player's trade at a continent shop: the money goes through the market's commons pool (Formula H) and a raw
# or crafted trade enters the market's books (P_eff, Formula L1's buy_pl / sell_pl, Formula G's q_sold). Returns what moved.
func _book_trade(c: Character, ctx: Dictionary, value: float, price: int, buy: bool) -> int:
	var money := MoneyLedger.new(_db, c)
	var m_rec: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
	var pool: String = "pool:%s" % str(m_rec.sect_id)
	var moved: int = int(money.transfer("player", pool, price, "shop_buy")) if buy else int(money.transfer(pool, "player", price, "shop_sell"))
	if buy and moved > 0:   # the player's purchases are part of the market's turnover (Sects F3's Turn_m)
		m_rec["turnover_player"] = float(m_rec.get("turnover_player", 0.0)) + moved
	if str(ctx.k) != "" and moved > 0:   # raw and crafted trades enter the market's books (P_eff, L1)
		WorldEconomy.record_player_trade(_gd, _db, str(ctx.region), str(ctx.k), value, buy, str(ctx.good))
		if not buy:
			if not m_rec.has("player"):
				m_rec["player"] = {}
			if not m_rec.player.has("sold_at"):
				m_rec.player["sold_at"] = {}
			if not m_rec.player.sold_at.has(str(ctx.place)):
				m_rec.player.sold_at[str(ctx.place)] = {}
			m_rec.player.sold_at[str(ctx.place)][str(ctx.k)] = float(m_rec.player.sold_at[str(ctx.place)].get(str(ctx.k), 0.0)) + value
	return moved


# Stamps provenance tags on a bought Tier-1 shelf item record (Rule 5 & Rule 8).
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
		return {"ok": false, "reason": str(acc.reason), "code": str(acc.reason), "message": str(acc.message)}
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != owner_of(place_id):
		return {"ok": false, "reason": "not_for_sale", "code": "not_for_sale", "message": "That item is not for sale here."}
	if not c.is_player and is_npc_trade_banned(item):
		return {"ok": false, "reason": "npc_trade_banned", "code": "npc_trade_banned", "message": "NPCs cannot acquire shelf-protected Rule 18 par manuals."}
	var avail_qty: int = maxi(1, int(item.get("qty", 1)))
	if qty < 1 or qty > avail_qty:
		return {"ok": false, "reason": "invalid_qty", "code": "invalid_qty", "message": "Invalid quantity %d (available %d)." % [qty, avail_qty]}
	if is_forbidden_manual_here(item, place_id):
		return {"ok": false, "reason": "forbidden_sect_manual", "code": "forbidden_sect_manual", "message": "Forbidden sect manual — traders here refuse to touch it."}
	var add_w: int = item_weight_unit(_gd, item) * qty
	if add_w > 0 and cargo_weight(_gd, _db, c.id) + add_w > cargo_capacity(_gd, _db, c.id):
		return {"ok": false, "reason": "cargo_full", "code": "cargo_full", "message": "Not enough carry capacity for %d× %s." % [qty, str(item.get("name", item_id))]}
	var place: Dictionary = _db.get_record("places", place_id)
	var ctx := _shop_ctx(item, place)
	var v_unit: float = float(_items.value_of(item))
	if not ctx.is_empty() and bool(ctx.raw) and str(ctx.good) != "":
		var m_rec: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
		var v_g: float = float(m_rec.get("classes", {}).get(str(ctx.k), {}).get("pool", {}).get(str(ctx.good), 0.0))
		var already: float = float(m_rec.get("player", {}).get("bought_g", {}).get(str(ctx.k), {}).get(str(ctx.good), 0.0))
		if already + float(qty) * v_unit > v_g + 1e-6:
			return {"ok": false, "reason": "pool_exhausted", "code": "pool_exhausted", "message": "Not enough %s left in this market's seasonal supply." % str(item.get("name", ctx.good))}
	var unit_price: int = buy_price(c, sheet, item, place_id)
	var total_price: int = qty * unit_price
	if c.linh_thach < total_price:
		return {"ok": false, "reason": "insufficient_stones", "code": "insufficient_stones", "message": "%s costs %d linh thạch; you have %d." % [str(item.name), total_price, c.linh_thach]}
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
	var msg: String = "Bought %s for %d linh thạch." % [iname, total_price] if qty == 1 else "Bought %dx %s for %d linh thạch." % [qty, iname, total_price]
	return {
		"ok": true,
		"reason": "",
		"message": msg,
		"item_id": bought_id,
		"qty": qty,
		"unit_price": unit_price,
		"total_price": total_price,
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
		return {"ok": false, "reason": str(vchk.reason), "code": str(vchk.code), "message": str(vchk.message), "total": 0}
	var item: Dictionary = vchk.item
	var avail_qty: int = maxi(1, int(item.get("qty", 1)))
	if qty < 1 or qty > avail_qty:
		return {"ok": false, "reason": "invalid_qty", "code": "invalid_qty", "message": "Invalid quantity %d (available %d)." % [qty, avail_qty], "total": 0}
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
	elif ctx.is_empty():
		total = qty * sell_price(c, sheet, item, place_id)
	elif not _has_slip_class(ctx):
		total = qty * sell_price(c, sheet, item, place_id)
	else:
		var eps_kind: String = WorldEconomy.kind_of_class(str(ctx.k))
		var vip_bq: Dictionary = GreatProjects.market_vip_terms(_gd, _db, c, place)
		var dp: float = _place_demand(ctx) * (float(vip_bq.dp_mult) if bool(vip_bq.active) else 1.0)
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
	var is_single_crafted: bool = (not ctx.is_empty() and qty == 1 and not bool(ctx.raw) and str(ctx.k) != "")
	var pool_avail: int = -1
	var capped_offer: int = total
	if not ctx.is_empty():
		var m_rec: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
		var pool: String = "pool:%s" % str(m_rec.sect_id)
		pool_avail = int(floorf(MoneyLedger.new(_db, c).balance(pool)))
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
func sell_bulk(c: Character, sheet: StatSheet, place_id: String, item_id: String, qty: int, opts: Dictionary = {}) -> Dictionary:
	var vchk: Dictionary = validate_outbound_item(c, place_id, item_id, true)
	if not bool(vchk.ok):
		return {"ok": false, "reason": str(vchk.reason), "code": str(vchk.code), "message": str(vchk.message), "paid": 0}
	var item: Dictionary = vchk.item
	var avail_qty: int = maxi(1, int(item.get("qty", 1)))
	if qty < 1 or qty > avail_qty:
		return {"ok": false, "reason": "invalid_qty", "code": "invalid_qty", "message": "Invalid quantity %d (available %d)." % [qty, avail_qty], "paid": 0}
	if bool(item.get("is_phu_bao", false)):
		return sell_phu_bao_collector(c, place_id, item_id, opts)
	if bool(vchk.get("is_natal", false)) and not bool(opts.get("confirm_natal", true)):
		return {
			"ok": false,
			"needs_confirm": true,
			"reason": "natal_confirm_required",
			"code": "natal_confirm_required",
			"natal_seasons": int(vchk.get("natal_seasons", 0)),
			"message": "Confirm breaking your Natal Treasure bond (%d seasons) to sell %s." % [int(vchk.get("natal_seasons", 0)), str(item.get("name", item_id))],
			"paid": 0,
		}
	var qres: Dictionary = sell_bulk_quote(c, sheet, place_id, item_id, qty)
	if not bool(qres.ok):
		return qres
	var offer_raw: int = int(qres.total)
	var place: Dictionary = _db.get_record("places", place_id)
	var ctx := _shop_ctx(item, place)
	var v_unit: float = float(_items.value_of(item))
	var paid: int = offer_raw
	var capped: bool = false
	var iname: String = str(item.get("name", item_id))
	if ctx.is_empty():
		c.linh_thach += offer_raw
	else:
		var pool_avail: int = int(qres.pool_avail)
		if pool_avail < offer_raw:
			if bool(qres.is_single_crafted):
				if pool_avail < 1:
					return {
						"ok": false,
						"reason": "pool_empty",
						"code": "pool_empty",
						"offer_raw": offer_raw,
						"capped_offer": 0,
						"paid": 0,
						"message": "The traders here have no spirit stones left this season.",
					}
				if not bool(opts.get("confirm_shortfall", false)):
					return {
						"ok": false,
						"needs_confirm": true,
						"reason": "pool_shortfall_confirm",
						"code": "pool_shortfall_confirm",
						"offer_raw": offer_raw,
						"capped_offer": pool_avail,
						"shortfall": offer_raw - pool_avail,
						"paid": 0,
						"message": "Pool can pay %d of %d linh thạch — forfeit %d?" % [pool_avail, offer_raw, offer_raw - pool_avail],
					}
				paid = _book_trade(c, ctx, float(qty) * v_unit, pool_avail, false)
				capped = true
			else:
				return {
					"ok": false,
					"reason": "pool_insufficient",
					"code": "pool_insufficient",
					"offer_raw": offer_raw,
					"pool_avail": pool_avail,
					"paid": 0,
					"message": "The traders here cannot pay %d linh thạch for %s this season." % [offer_raw, iname],
				}
		else:
			paid = _book_trade(c, ctx, float(qty) * v_unit, offer_raw, false)
	if avail_qty > qty:
		item["qty"] = avail_qty - qty
	else:
		_db.remove("items", item_id)
		clear_natal_on_voluntary_outbound(c, item_id)
	var sync_events: Array = []
	if str(item.get("kind", "")) == "talisman":
		sync_events = Array(Talismans.sync_slotted_loadout(_db, c, [item_id]).get("events", []))
	var msg: String = "Sold %s for %d linh thạch." % [iname, paid] if qty == 1 else "Sold %dx %s for %d linh thạch." % [qty, iname, paid]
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
		"sync_events": sync_events,
	}


## Sells one unit of an owned item at a market place. Returns `{ok, reason, message, paid, ...}`.
func sell(c: Character, sheet: StatSheet, place_id: String, item_id: String, opts: Dictionary = {}) -> Dictionary:
	return sell_bulk(c, sheet, place_id, item_id, 1, opts)


## Read-only preview quote for exact 3-branch *Phù Bảo* private collector resale (market.md Formula F4,
## talismans.md F5, AC-MK-08b, AC-TG-26). Never mutates `(talisman, 4)` `sell_pl`, `S`, or `q_sold`.
func phu_bao_collector_quote(c: Character, item: Dictionary, place_id: String = "") -> Dictionary:
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var ratio: float = float(cfg.shop.get("phu_bao_collector_ratio", cfg.shop.get("sr_fin", 0.6)))
	if item.is_empty() or not bool(item.get("is_phu_bao", false)):
		return {"ok": false, "reason": "not_phu_bao", "branch": 0, "value_of": 0, "slip_eff": 1.0, "offer_raw": 0, "capped_offer": 0, "pool_avail": 0, "is_capped": false, "shortfall": 0}
	if int(item.get("charges", 0)) <= 0:
		return {"ok": false, "reason": "spent_phu_bao", "branch": 0, "value_of": 0, "slip_eff": 1.0, "offer_raw": 0, "capped_offer": 0, "pool_avail": 0, "is_capped": false, "shortfall": 0}
	var eff_pid: String = place_id if place_id != "" else (c.location_id if c != null else "")
	var place: Dictionary = _db.get_record("places", eff_pid)
	var v_pb: int = _items.value_of(item)
	if v_pb <= 0:
		return {"ok": false, "reason": "spent_phu_bao", "branch": 0, "value_of": 0, "slip_eff": 1.0, "offer_raw": 0, "capped_offer": 0, "pool_avail": 0, "is_capped": false, "shortfall": 0}
	# Branch 1: Off-continent (`db.count(WorldEconomy.TABLE) == 0`)
	if _db.count(WorldEconomy.TABLE) == 0:
		if place.is_empty() or not bool(place.get("market", false)):
			return {"ok": false, "reason": "no_market", "branch": 1, "value_of": v_pb, "slip_eff": 1.0, "offer_raw": 0, "capped_offer": 0, "pool_avail": 0, "is_capped": false, "shortfall": 0}
		var offer_b1: int = maxi(1, int(floor(float(v_pb) * ratio)))
		return {
			"ok": true,
			"reason": "",
			"branch": 1,
			"value_of": v_pb,
			"slip_eff": 1.0,
			"offer_raw": offer_b1,
			"capped_offer": offer_b1,
			"pool_avail": offer_b1,
			"is_capped": false,
			"shortfall": 0,
		}
	# On-continent: resolve regional market sect
	var sect_id: String = MoneyLedger.market_sect_of(_db, eff_pid)
	if sect_id == "":
		# Branch 2: On-continent marketless -> refused (0 LT, item kept)
		return {
			"ok": false,
			"reason": "no_regional_market",
			"branch": 2,
			"value_of": v_pb,
			"slip_eff": 1.0,
			"offer_raw": maxi(1, int(floor(float(v_pb) * ratio))),
			"capped_offer": 0,
			"pool_avail": 0,
			"is_capped": false,
			"shortfall": 0,
		}
	var acc: Dictionary = market_access_check(eff_pid, c.sect_id if c != null else "")
	if not bool(acc.ok):
		return {
			"ok": false,
			"reason": str(acc.reason),
			"branch": 3,
			"value_of": v_pb,
			"slip_eff": 1.0,
			"offer_raw": 0,
			"capped_offer": 0,
			"pool_avail": 0,
			"is_capped": false,
			"shortfall": 0,
		}
	# Branch 3: On-continent regional market with read-only talisman4 slippage (`V = 0`)
	var mid: String = WorldEconomy.market_id(sect_id)
	var m: Dictionary = _db.get_record(WorldEconomy.TABLE, mid)
	var slip_eff: float = 1.0
	var q_sold: float = float(m.get("player", {}).get("sold_at", {}).get(eff_pid, {}).get("talisman4", 0.0))
	var cr_v: Variant = m.get("crafted", null)
	if cr_v is Dictionary and (cr_v as Dictionary).has("talisman4"):
		var t4: Dictionary = (cr_v as Dictionary)["talisman4"] as Dictionary
		var d_t4: float = maxf(float(t4.get("d", 0.0)), float(t4.get("d_min", 0.0)))
		var dp_t4: float = _place_demand_from_base(str(place.get("region_id", "")), str(place.get("kind", "")), d_t4)
		slip_eff = EconomyRules.slip_read_only(cfg, "talisman", q_sold, dp_t4)
	var offer_raw: int = maxi(1, int(floor(float(v_pb) * ratio * slip_eff)))
	var pool_avail: int = int(floorf(MoneyLedger.new(_db, c).balance("pool:%s" % sect_id)))
	if pool_avail < 1:
		return {
			"ok": false,
			"reason": "pool_empty",
			"branch": 3,
			"value_of": v_pb,
			"slip_eff": slip_eff,
			"offer_raw": offer_raw,
			"capped_offer": 0,
			"pool_avail": 0,
			"is_capped": true,
			"shortfall": offer_raw,
			"sect_id": sect_id,
		}
	var capped_offer: int = mini(pool_avail, offer_raw)
	return {
		"ok": true,
		"reason": "",
		"branch": 3,
		"value_of": v_pb,
		"slip_eff": slip_eff,
		"offer_raw": offer_raw,
		"capped_offer": capped_offer,
		"pool_avail": pool_avail,
		"is_capped": capped_offer < offer_raw,
		"shortfall": maxi(0, offer_raw - capped_offer),
		"sect_id": sect_id,
	}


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


## Executes exact 3-branch *Phù Bảo* private collector resale (market.md Rule 7 & F4, talismans.md F5, AC-MK-08b).
## Never mutates `(talisman, 4)` `sell_pl`, `S`, or `q_sold`. Requires `opts.confirm_shortfall = true` on Branch 3
## pool cap (`AC-TG-26`). Clears voluntary Natal bond if applicable.
func sell_phu_bao_collector(c: Character, place_id: String, item_id: String, opts: Dictionary = {}) -> Dictionary:
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty():
		return {"ok": false, "reason": "not_owned", "code": "not_owned", "branch": 0, "paid": 0, "message": "You do not own %s." % item_id}
	if not bool(item.get("is_phu_bao", false)):
		return {"ok": false, "reason": "not_phu_bao", "code": "not_phu_bao", "branch": 0, "paid": 0, "message": "%s is not a Phù Bảo." % str(item.get("name", item_id))}
	# Validate item-level outbound guards (bound/reserved/consigned/equipped/spent/ownership) first
	var v_item: Dictionary = validate_outbound_item(c, place_id, item_id, false)
	if not bool(v_item.ok):
		return {"ok": false, "reason": str(v_item.reason), "code": str(v_item.code), "branch": 0, "paid": 0, "message": str(v_item.message)}
	var q: Dictionary = phu_bao_collector_quote(c, item, place_id)
	var branch: int = int(q.get("branch", 0))
	if not bool(q.ok):
		var rsn: String = str(q.get("reason", "refused"))
		var msg_err: String = "Cannot sell Phù Bảo here."
		if rsn == "no_market":
			msg_err = "There is no market here."
		elif rsn == "no_regional_market":
			msg_err = "No regional market collector operates here."
		elif rsn == "market_embargoed":
			msg_err = "This market is embargoed to outsiders."
		elif rsn == "market_closed":
			msg_err = "This market is closed."
		elif rsn == "pool_empty":
			msg_err = "The traders here have no spirit stones left this season."
		return {
			"ok": false,
			"reason": rsn,
			"code": rsn,
			"branch": branch,
			"offer_raw": int(q.get("offer_raw", 0)),
			"capped_offer": int(q.get("capped_offer", 0)),
			"slip_eff": float(q.get("slip_eff", 1.0)),
			"paid": 0,
			"message": msg_err,
		}
	if bool(v_item.get("is_natal", false)) and not bool(opts.get("confirm_natal", true)):
		return {
			"ok": false,
			"needs_confirm": true,
			"reason": "natal_confirm_required",
			"code": "natal_confirm_required",
			"branch": branch,
			"natal_seasons": int(v_item.get("natal_seasons", 0)),
			"paid": 0,
			"message": "Confirm breaking your Natal Treasure bond to sell %s." % str(item.get("name", item_id)),
		}
	var offer_raw: int = int(q.offer_raw)
	var capped_offer: int = int(q.capped_offer)
	var is_capped: bool = bool(q.is_capped)
	if is_capped and not bool(opts.get("confirm_shortfall", false)):
		return {
			"ok": false,
			"needs_confirm": true,
			"reason": "pool_shortfall_confirm",
			"code": "pool_shortfall_confirm",
			"branch": branch,
			"offer_raw": offer_raw,
			"capped_offer": capped_offer,
			"shortfall": offer_raw - capped_offer,
			"slip_eff": float(q.slip_eff),
			"paid": 0,
			"message": "Pool can pay %d of %d linh thạch — forfeit %d?" % [capped_offer, offer_raw, offer_raw - capped_offer],
		}
	var paid: int = 0
	if branch == 1:
		paid = MoneyLedger.player_take(_db, c, "", float(offer_raw), "phu_bao_sell")
	else:
		var pool: String = "pool:%s" % str(q.get("sect_id", ""))
		paid = MoneyLedger.player_take(_db, c, pool, float(capped_offer), "phu_bao_sell")
	var iname: String = str(item.get("name", item_id))
	_db.remove("items", item_id)
	clear_natal_on_voluntary_outbound(c, item_id)
	var sync_events: Array = Array(Talismans.sync_slotted_loadout(_db, c, [item_id]).get("events", []))
	return {
		"ok": true,
		"reason": "",
		"branch": branch,
		"offer_raw": offer_raw,
		"capped_offer": capped_offer,
		"capped": is_capped,
		"slip_eff": float(q.slip_eff),
		"paid": paid,
		"sync_events": sync_events,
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
				if not ItemFactory.is_stackable(own):
					continue
				var own_key: Array = ItemFactory.stack_key(own)
				if not own_key.is_empty() and own_key == key:
					own["qty"] = int(own.get("qty", 1)) + int(item.get("qty", 1))
					return str(own.id)
	return _db.add("items", item)


# --- Carry Capacity (AC-TG-45) ----------------------------------------------------

## Carry weight of a single unit (`qty == 1`) of [param item] (`storage` containers and planted herbs weigh 0).
static func item_weight_unit(gd: GameData, item: Dictionary) -> int:
	var kind: String = str(item.get("kind", ""))
	if kind == "storage":
		return 0
	if kind == "herb" and int(item.get("plot", -1)) >= 0:
		return 0
	if kind == "material":
		var mat: Dictionary = gd.material(str(item.get("template", "")))
		return maxi(0, int(mat.get("weight", item.get("weight", 1))))
	if item.has("weight"):
		return maxi(0, int(item.get("weight", 1)))
	return 1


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
		var def_cap: int = int(caps_by_r[clampi(r - 1, 0, maxi(0, caps_by_r.size() - 1))]) if not caps_by_r.is_empty() else 150
		cap = maxi(cap, int(it.get("capacity", def_cap)))
	return cap


# --- Companion Stage-1 / Stage-2B Evaluation (market.md Rule 11 & F7, AC-SB-16) ---

## Evaluates Stage-1 static compatibility (`fit_raw`) and Stage-2B deterministic domain-fit (`g_eval`)
## for an NPC record [param npc] considering a `beast_egg` or `insect_brood` [param item]
## (design/gdd/market.md Rule 11 & Formula F7; design/gdd/spirit-beasts.md Rules 6, 8, AC-SB-16).
## Pure read-only: never mutates [param npc] or [param db].
## Returns `{eligible, fit_raw, g_eval, elem_match, tag_overlap, reason}`.
static func evaluate_companion_offer(gd: GameData, db: WorldDB, npc: Dictionary, item: Dictionary) -> Dictionary:
	var kind: String = str(item.get("kind", ""))
	if kind != "beast_egg" and kind != "insect_brood":
		return {"eligible": false, "fit_raw": 0.0, "g_eval": 0.0, "elem_match": 0.0, "tag_overlap": 0.0, "reason": "not_companion_item"}
	var bt_cfg: Dictionary = gd.file("creatures_linh_thu")
	var lt_cfg: Dictionary = gd.file("creatures_linh_trung")
	var npc_realm: int = int(npc.get("realm_index", 0))
	var skills_v: Variant = npc.get("skills", {})
	var skills: Dictionary = skills_v as Dictionary if skills_v is Dictionary else {}
	var ngu_thu_lv: int = int((skills.get("ngu_thu", {}) as Dictionary).get("level", 0)) if skills.get("ngu_thu", {}) is Dictionary else 0
	var caps: Array = Array(npc.get("capabilities", []))
	var has_cap16: bool = Refinery.arr_has_int(caps, 16)
	var raw_beasts: Array = Array(npc.get("beasts", []))
	var owned_beasts: int = 0
	for bid in raw_beasts:
		if db != null:
			var brec: Dictionary = db.get_record("people", str(bid))
			if brec.is_empty() or bool(brec.get("alive", true)):
				owned_beasts += 1
		else:
			owned_beasts += 1
	var th_map: Dictionary = npc.get("thien_phu", {}) if npc.get("thien_phu", {}) is Dictionary else {}
	var than_hon: float = float(th_map.get("than_hon", 50.0))
	var max_beasts: int = int(bt_cfg.get("max_beasts_base", 1)) + int(than_hon / maxf(1.0, float(bt_cfg.get("than_hon_per_extra_beast", 40.0))))
	if has_cap16:
		max_beasts += int(gd.capability(16).get("params", {}).get("extra_beasts", 2))
	var free_beast_slots: int = maxi(0, max_beasts - owned_beasts)
	var colonies: Array = Array(npc.get("insect_colonies", []))
	var max_colonies: int = int(lt_cfg.get("colony_slots_base", 1)) + int(ngu_thu_lv / maxi(1, int(lt_cfg.get("colony_slots_per_skill_levels", 3))))
	if has_cap16:
		max_colonies += int(gd.capability(16).get("params", {}).get("extra_colony_slots", 1))
	var free_colony_slots: int = maxi(0, max_colonies - colonies.size())

	# Stage-1 usability gate (market.md Rule 11)
	var reason: String = ""
	var usable: bool = true
	if kind == "beast_egg":
		if int(item.get("realm_index", 0)) > npc_realm:
			usable = false
			reason = "realm_too_high"
		elif free_beast_slots < 1:
			usable = false
			reason = "no_free_beast_slot"
	else:
		var sp_id: String = str(item.get("species_id", ""))
		if int(item.get("tier", 0)) > npc_realm:
			usable = false
			reason = "realm_too_high"
		elif free_colony_slots < 1:
			usable = false
			reason = "no_free_colony_slot"
		else:
			for col in colonies:
				if col is Dictionary and str((col as Dictionary).get("species_id", "")) == sp_id:
					usable = false
					reason = "duplicate_species"
					break

	# Stage-1 elem_match (market.md Formula F7)
	var item_el: String = str(item.get("element", ""))
	var elem_match: float = 0.0
	if item_el != "":
		var lc_v: Variant = npc.get("linh_can", npc.get("root", {}))
		var lc: Dictionary = lc_v as Dictionary if lc_v is Dictionary else {}
		var els: Dictionary = lc.get("elements", {}) if lc.get("elements", {}) is Dictionary else {}
		var vars: Dictionary = lc.get("variants", {}) if lc.get("variants", {}) is Dictionary else {}
		var direct: bool = float(els.get(item_el, 0.0)) > 0.0 or float(vars.get(item_el, 0.0)) > 0.0
		var const_match: bool = false
		var constituents: Array = Array(bt_cfg.get("variant_constituents", {}).get(item_el, []))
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
			if cp_names.has(item_el):
				cp_match = true
			else:
				for cel in constituents:
					if cp_names.has(str(cel)):
						cp_match = true
						break
		if direct and cp_match:
			elem_match = 1.0
		elif direct or const_match:
			elem_match = 0.5
		else:
			elem_match = -0.70

	# Stage-1 tag_overlap (market.md Formula F7)
	var item_tags: Array = Array(item.get("tags", []))
	var tag_overlap: float = 0.50
	if not item_tags.is_empty():
		var npc_tags := {}
		if ngu_thu_lv > 0 or owned_beasts > 0 or not colonies.is_empty():
			npc_tags["companion"] = true
			npc_tags["beast"] = true
			npc_tags["insect"] = true
			npc_tags["swarm"] = true
			for col in colonies:
				if col is Dictionary:
					var csid: String = str((col as Dictionary).get("species_id", ""))
					if csid != "":
						npc_tags[csid] = true
			if db != null:
				for bid in raw_beasts:
					var brec: Dictionary = db.get_record("people", str(bid))
					for bt in Array(brec.get("tags", [])):
						npc_tags[str(bt)] = true
		var hits: int = 0
		for itg in item_tags:
			if npc_tags.has(str(itg)):
				hits += 1
		tag_overlap = float(hits) / float(item_tags.size())

	var fit_raw: float = clampf(0.50 * elem_match + 0.50 * tag_overlap, -0.35, 1.40)
	if not usable or fit_raw < 0.0:
		return {
			"eligible": false,
			"fit_raw": fit_raw,
			"g_eval": 0.0,
			"elem_match": elem_match,
			"tag_overlap": tag_overlap,
			"reason": reason if reason != "" else "negative_fit",
		}

	# Stage-2B domain-fit dispatch (market.md Rule 11)
	if ngu_thu_lv <= 0:
		return {
			"eligible": true,
			"fit_raw": fit_raw,
			"g_eval": 0.0,
			"elem_match": elem_match,
			"tag_overlap": tag_overlap,
			"reason": "no_ngu_thu",
		}
	var rt_fit: float = 0.0
	if kind == "beast_egg":
		rt_fit = clampf(float(int(item.get("rarity", 1)) - 2) / 3.0, 0.0, 1.0)
	else:
		rt_fit = clampf(float(int(item.get("tier", 0))) / 4.0, 0.0, 1.0)
	var g_eval: float = clampf(0.30 + 0.30 * rt_fit + 0.30 * fit_raw, 0.0, 1.0)
	return {
		"eligible": true,
		"fit_raw": fit_raw,
		"g_eval": g_eval,
		"elem_match": elem_match,
		"tag_overlap": tag_overlap,
		"reason": "",
	}


# --- Sect Beast Hall (Ngự Thú Đường — spirit-beasts.md Rules 6 & 8, AC-SB-16) -----

## Computes the Sect Beast Hall purchase price for a starter companion item:
## `ceil(sect_hall_price_mult * value - 1e-9)` (`144` LT for `120`-LT starter eggs/broods).
static func sect_beast_hall_price(gd: GameData, item: Dictionary) -> int:
	var bt_cfg: Dictionary = gd.file("creatures_linh_thu")
	var mult: float = float(bt_cfg.get("sect_hall_price_mult", 1.2))
	var val: int = ItemFactory.new(gd).value_of(item)
	return maxi(1, int(ceil(mult * float(val) - 1e-9)))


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
func buy_sect_beast_hall(c: Character, sect_id: String, offer_kind: String = "beast_egg", opts: Dictionary = {}) -> Dictionary:
	if bool(opts.get("look_only", false)):
		return {"ok": false, "reason": "event_waiting", "message": "Cannot purchase while an event waits."}
	var sect: Dictionary = _db.get_record("sects", sect_id)
	if sect.is_empty() or str(sect.get("status", "active")) != "active":
		return {"ok": false, "reason": "sect_inactive", "message": "This sect is not active."}
	var sm := SectMembers.new(_gd, _db)
	var st_rec: Dictionary = _db.get_record(SectMembers.TABLE, "%s:%s" % [sect_id, c.id])
	if not st_rec.is_empty() and bool(st_rec.get("beast_hall_claimed", false)):
		return {"ok": false, "reason": "already_claimed", "message": "You have already claimed a starter companion from this sect in this life."}
	var openness: int = int(sect.get("dials", {}).get("openness", 2))
	if openness <= 0 and c.sect_id != sect_id:
		return {"ok": false, "reason": "sect_embargoed", "message": "%s's Beast Hall is closed to outsiders." % str(sect.get("name", sect_id))}
	var bt_cfg: Dictionary = _gd.file("creatures_linh_thu")
	var min_st: float = float(bt_cfg.get("sect_hall_min_standing", 10))
	var cur_st: float = sm.standing(sect_id, c.id)
	if cur_st < min_st:
		return {"ok": false, "reason": "standing_too_low", "message": "Requires standing >= %d with %s (have %.0f)." % [int(min_st), str(sect.get("name", sect_id)), cur_st]}
	var item: Dictionary
	if offer_kind == "beast_egg":
		var fid: String = str(opts.get("family_id", _sect_starter_family(sect)))
		item = _items.beast_egg(fid, 1)
	elif offer_kind == "insect_brood":
		var sp_id: String = str(opts.get("species_id", _sect_starter_species(sect)))
		item = _items.insect_brood(sp_id, 0)
	else:
		return {"ok": false, "reason": "invalid_offer", "message": "Invalid Beast Hall offer kind '%s'." % offer_kind}
	if cargo_weight(_gd, _db, c.id) + item_weight(_gd, item) > cargo_capacity(_gd, _db, c.id):
		return {"ok": false, "reason": "cargo_full", "message": "Not enough carry capacity for %s." % str(item.name)}
	var price: int = sect_beast_hall_price(_gd, item)
	if c.linh_thach < price:
		return {"ok": false, "reason": "insufficient_stones", "message": "%s costs %d linh thạch; you have %d." % [str(item.name), price, c.linh_thach]}
	var paid: int = MoneyLedger.player_pay(_db, c, "sect:" + sect_id, price, "sect_beast_hall")
	sm.record(sect_id, c.id)["beast_hall_claimed"] = true
	var item_id: String = add_or_merge(c, item)
	return {
		"ok": true,
		"reason": "",
		"item_id": item_id,
		"price": price,
		"paid": paid,
		"message": "Purchased %s from %s Beast Hall for %d linh thạch." % [str(item.name), str(sect.get("name", sect_id)), price],
	}


func _sect_starter_family(sect: Dictionary) -> String:
	var bt_cfg: Dictionary = _gd.file("creatures_linh_thu")
	var fams: Dictionary = bt_cfg.get("beast_families", {})
	var order: Array = Array(bt_cfg.get("family_inference_order", []))
	if order.is_empty():
		order = fams.keys()
		order.sort()
	var sect_els: Array = _sect_elements(sect)
	var fit: Array = []
	for fid in order:
		var fs: String = str(fid)
		var fdef: Dictionary = fams.get(fs, {})
		if not sect_els.is_empty() and sect_els.has(str(fdef.get("default_element", ""))):
			fit.append(fs)
	var pool: Array = fit if not fit.is_empty() else order
	if pool.is_empty():
		return "crane_raptor"
	return str(pool[RngUtils.keyed_index("sect_beast_hall:fam:" + str(sect.get("id", "")), pool.size())])


func _sect_starter_species(sect: Dictionary) -> String:
	var lt_cfg: Dictionary = _gd.file("creatures_linh_trung")
	var species_map: Dictionary = lt_cfg.get("species", {})
	var order: Array = species_map.keys()
	order.sort()
	var sect_els: Array = _sect_elements(sect)
	var fit: Array = []
	for sid in order:
		var ss: String = str(sid)
		var sdef: Dictionary = species_map.get(ss, {})
		if not sect_els.is_empty() and sect_els.has(str(sdef.get("element", ""))):
			fit.append(ss)
	var pool: Array = fit if not fit.is_empty() else order
	if pool.is_empty():
		return "thiet_khai"
	return str(pool[RngUtils.keyed_index("sect_beast_hall:sp:" + str(sect.get("id", "")), pool.size())])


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
