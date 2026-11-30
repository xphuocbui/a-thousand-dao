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


func _init(gd: GameData, db: WorldDB, items: ItemFactory) -> void:
	_gd = gd
	_db = db
	_items = items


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


## Regenerates stock if the place has a market and the stock is older than the restock period.
func ensure_stock(rng: RandomNumberGenerator, place_id: String, year: int, realm_index: int, root: LinhCan = null) -> void:
	var place: Dictionary = _db.get_record("places", place_id)
	if place.is_empty() or not bool(place.get("market", false)):
		return
	restock_raw(place_id)   # raw goods: a view of the market's pools, each season (continent only)
	var cfg: Dictionary = _gd.session().market
	if place.has("stock_year") and year - int(place.stock_year) < int(cfg.restock_every_years):
		return
	var on_continent: bool = not _shop_ctx({"kind": "herb", "template": "ngung_khi_thao"}, place).is_empty()
	for old in stock(place_id):
		if not bool(old.get("reserved", false)) and not (on_continent and str(old.get("kind", "")) in ["herb", "material"]):
			_db.remove("items", old.id)
	var owner: String = owner_of(place_id)
	var tier: int = clampi(realm_index, 0, _gd.realms().size() - 1)
	var barred: Array = breakthrough_main_herbs(_gd)
	var herbs: Array = _gd.herbs().filter(func(t): return int(t.rarity) <= int(cfg.stock_herb_rarity_max) and not barred.has(t.id))
	if on_continent:   # raw goods come from the market's pools instead (restock_raw, once a season)
		herbs = []
	for i in int(cfg.stock_herbs) if not herbs.is_empty() else 0:
		var t: Dictionary = RngUtils.weighted_pick(rng, herbs.map(func(x): return {"id": x.id, "weight": 1.0 / float(x.rarity)}))
		var h: Dictionary = _items.herb(t.id, RngUtils.range_f(rng, [0.0, float(cfg.aged_herb_max_years)]))
		h["owner_id"] = owner
		_db.add("items", h)
	for i in int(cfg.stock_artifacts):
		var a: Dictionary = _items.artifact(rng, tier, _items.roll_grade(rng, int(cfg.stock_artifact_grade_base) + tier / 2))
		a["owner_id"] = owner
		_db.add("items", a)
	var price_cap: float = float(_gd.realm_budget(tier).get("pill_price_max", 0)) * float(cfg.stock_pill_price_budget_mult)
	var next_tag: String = ""
	if tier + 1 < _gd.realms().size():
		next_tag = str(_gd.realm(tier + 1).entry_requirement.item_tag)
	var recipes: Array = []
	for r in _gd.recipes():
		if r.effect.type == "breakthrough":
			if str(r.effect.get("tag", "")) == next_tag and rng.randf() < float(cfg.stock_breakthrough_pill_chance):
				recipes.append(r)
		elif float(r.price) <= price_cap:
			recipes.append(r)
	for i in int(cfg.stock_pills):
		if recipes.is_empty():
			break
		var r: Dictionary = RngUtils.pick(rng, recipes)
		var p: Dictionary = _items.pill(r.id, rng.randi_range(0, int(cfg.stock_pill_quality_max)), rng.randi_range(1, int(cfg.stock_pill_qty_max)))
		p["owner_id"] = owner
		_db.add("items", p)
	var mat_rarity: int = int(_gd.realm_budget(tier).get("material_rarity_max", 2))
	for i in int(cfg.get("stock_materials", 0)) if not on_continent else 0:
		var m: Dictionary = _items.random_material(rng, mat_rarity)
		m["qty"] = rng.randi_range(1, int(cfg.get("stock_material_qty_max", 1)))
		m["owner_id"] = owner
		_db.add("items", m)
	for i in int(cfg.stock_cong_phap):
		var cp_kind: String = "secret" if rng.randf() < float(cfg.get("stock_secret_art_chance", 0.0)) else "main"
		var cp: Dictionary = _items.cong_phap(rng, clampi(tier, 0, 3), [], "", {"kind": cp_kind, "root": root})
		cp["owner_id"] = owner
		_db.add("items", cp)
	place["stock_year"] = year


## Resolves and caches `m["primary_market_place_id"]` for market [param m] (spirit-beasts.md Rule 6,
## market.md Rule 4): returns `m.hub_place_id` when that hub has `market == true`, else the highest-`w_place`
## `place.market == true` settlement in `m.id`, tie-broken by shortest Euclidean distance to `m.hub_tile`
## then `place_id` ascending.
static func resolve_primary_market_place(gd: GameData, db: WorldDB, m: Dictionary) -> String:
	if m.is_empty():
		return ""
	var mid: String = str(m.get("id", ""))
	var hub_id: String = str(m.get("hub_place_id", ""))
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
	for p in db.all("places"):
		if not bool(p.get("market", false)):
			continue
		if WorldEconomy.market_of_region(db, db.get_record("regions", str(p.get("region_id", "")))) != mid:
			continue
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
	if place.is_empty() or not bool(place.get("market", false)):
		return
	var ctx := _shop_ctx({"kind": "herb", "template": "ngung_khi_thao"}, place)
	if ctx.is_empty():
		return
	var m: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
	if int(place.get("shelf_season", -1)) == int(m.get("season", 0)):
		return
	place["shelf_season"] = int(m.get("season", 0))
	for old in stock(place_id):
		if str(old.get("kind", "")) in ["herb", "material"] and not bool(old.get("reserved", false)) and not bool(old.get("shelf_protected", false)):
			_db.remove("items", old.id)
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var w: Dictionary = cfg.shop.w_place
	var tot_w: float = 0.0
	for p in _db.all("places"):
		if bool(p.get("market", false)) and WorldEconomy.market_of_region(_db, _db.get_record("regions", str(p.get("region_id", "")))) == str(ctx.market):
			tot_w += float(w.get(str(p.get("kind", "")), 1.0))
	var share: float = float(w.get(str(place.get("kind", "")), 1.0)) / maxf(tot_w, 1.0)
	var owner: String = owner_of(place_id)
	var barred: Array = breakthrough_main_herbs(_gd)
	var primary_id: String = resolve_primary_market_place(_gd, _db, m)
	for cid in m.classes:
		var pool: Dictionary = m.classes[cid].pool
		var goods: Array = pool.keys()
		goods.sort()
		for g in goods:
			var gs: String = str(g)
			if barred.has(gs):
				continue
			var v: float = TradeGoods.unit_value(_gd, gs)
			if float(pool[g]) < v:   # an unshelved good is not on any shelf
				continue
			var units: int = int(floor(share * float(pool[g]) / v))
			if place_id == primary_id:
				units = maxi(1, units)
			if units <= 0:
				continue
			if not _gd.herb(gs).is_empty():
				for i in mini(units, int(cfg.shelf.herb_max)):
					var h: Dictionary = _items.herb(gs, float(_gd.herb(gs).get("mature_years", 1)))
					h["owner_id"] = owner
					_db.add("items", h)
			elif not _gd.material(gs).is_empty():
				var mt: Dictionary = _items.material(gs, mini(units, int(cfg.shelf.material_max)))
				mt["owner_id"] = owner
				_db.add("items", mt)


## Rule 18: stocks a reserved copy of each par-tier single-element main method for every realm
## from Core Formation up. The copies survive restocks and appear once per manual.
func stock_guaranteed(place_id: String) -> void:
	var owner: String = owner_of(place_id)
	var have: Array = stock(place_id).map(func(it): return str(it.get("tech_id", "")))
	for r in range(2, _gd.realms().size()):
		var par: int = CongPhap.par_tier(_gd, r)
		for e in _gd.element_cycle():
			var m: Dictionary = _par_manual(par, str(e))
			if m.is_empty() or have.has(str(m.tech_id)):
				continue
			m["reserved"] = true
			m["owner_id"] = owner
			_db.add("items", m)
			have.append(str(m.tech_id))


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


## Mị lực price factor: 1 - (Mị lực - 50) x per_point when buying.
func _charm(c: Character, sheet: StatSheet) -> float:
	return (sheet.effective("mi_luc", c) - 50.0) * float(_gd.session().market.mi_luc_price_per_point)


## The class an item trades in (Regional Economy & Trade rule 4, Trade Goods rule 8a): a herb or material is a raw good
## of its kind and rarity band ([method WorldEconomy.class_of]); anything else is a finished good, priced at P = 1
## until Trade Goods' crafted classes exist. {raw, k (class id), good}.
func item_class(item: Dictionary) -> Dictionary:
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


## Price to buy one unit. On the continent: Regional Economy & Trade Formula G at the shop's region's local price (raw
## goods at the bulk spread, no charm; finished goods at the retail spread with charm); elsewhere the flat built price.
func buy_price(c: Character, sheet: StatSheet, item: Dictionary, place_id: String = "") -> int:
	var ctx := _shop_ctx(item, _place_for(item, place_id))
	if not ctx.is_empty():
		var mi: int = int(sheet.effective("mi_luc", c))
		return EconomyRules.buy_price(_gd.file(WorldEconomy.FILE), float(_items.value_of(item)), float(ctx.p_loc), bool(ctx.raw), str(ctx.kind), mi, 0, float(ctx.sf))
	var v: float = float(_items.value_of(item)) * float(_gd.session().market.buy_markup) * (1.0 - _charm(c, sheet))
	return maxi(1, int(ceilf(v - 1e-6)))


## Price received for selling one unit at [param place_id] (Formula G with the sell slippage of what the player already
## sold of the class there this season; the flat built price off the continent).
func sell_price(c: Character, sheet: StatSheet, item: Dictionary, place_id: String = "") -> int:
	var ctx := _shop_ctx(item, _place_for(item, place_id if place_id != "" else c.location_id))
	if not ctx.is_empty():
		var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
		var v: float = float(_items.value_of(item))
		var sl: float = 1.0
		if bool(ctx.raw):
			sl = EconomyRules.slip(cfg, WorldEconomy.kind_of_class(str(ctx.k)), _sold_here(ctx), v, _place_demand(ctx))
		var mi: int = int(sheet.effective("mi_luc", c))
		return EconomyRules.sell_price(cfg, v, float(ctx.p_loc), bool(ctx.raw), str(ctx.kind), mi, 0, float(ctx.sf), _tar_in(item, ctx), sl)
	var vv: float = float(_items.value_of(item)) * float(_gd.session().market.sell_ratio) * (1.0 + _charm(c, sheet))
	return maxi(1, int(floorf(vv + 1e-6)))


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


# Formula G's Dp: the place's share of its region's demand for the class, by settlement weight.
func _place_demand(ctx: Dictionary) -> float:
	var cfg: Dictionary = _gd.file(WorldEconomy.FILE)
	var m: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
	var d_r: float = float(m.regions.get(str(ctx.region), {}).get("d_r", {}).get(str(ctx.k), 0.0))
	var w: Dictionary = cfg.shop.w_place
	var tot: float = 0.0
	for pid in _db.get_record("regions", str(ctx.region)).get("places", []):
		tot += float(w.get(str(_db.get_record("places", str(pid)).get("kind", "")), 0.0))
	return maxf(1.0, d_r * float(w.get(str(ctx.kind), 0.0)) / maxf(1.0, tot))


# The player's trade at a continent shop: the money goes through the market's commons pool (Formula H) and a raw
# trade enters the market's books (P_eff, Formula L1's buy_pl / sell_pl, Formula G's q_sold). Returns what moved.
func _book_trade(c: Character, ctx: Dictionary, value: float, price: int, buy: bool) -> int:
	var money := MoneyLedger.new(_db, c)
	var pool: String = "pool:%s" % str(_db.get_record(WorldEconomy.TABLE, str(ctx.market)).sect_id)
	var moved: int = int(money.transfer("player", pool, price, "shop_buy")) if buy else int(money.transfer(pool, "player", price, "shop_sell"))
	if buy and moved > 0:   # the player's purchases are part of the market's turnover (Sects F3's Turn_m)
		var mk: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
		mk["turnover_player"] = float(mk.get("turnover_player", 0.0)) + moved
	if str(ctx.k) != "" and moved > 0:   # raw and crafted trades enter the market's books (P_eff, L1)
		WorldEconomy.record_player_trade(_gd, _db, str(ctx.region), str(ctx.k), value, buy, str(ctx.good))
		if not buy:
			var m: Dictionary = _db.get_record(WorldEconomy.TABLE, str(ctx.market))
			if not m.player.has("sold_at"):
				m.player["sold_at"] = {}
			if not m.player.sold_at.has(str(ctx.place)):
				m.player.sold_at[str(ctx.place)] = {}
			m.player.sold_at[str(ctx.place)][str(ctx.k)] = float(m.player.sold_at[str(ctx.place)].get(str(ctx.k), 0.0)) + value
	return moved


## Buys one unit (stacks split). Returns {ok, message, item_id}.
func buy(c: Character, sheet: StatSheet, place_id: String, item_id: String) -> Dictionary:
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or item.owner_id != owner_of(place_id):
		return {"ok": false, "message": "That item is not for sale here."}
	var price: int = buy_price(c, sheet, item, place_id)
	if c.linh_thach < price:
		return {"ok": false, "message": "%s costs %d linh thạch; you have %d." % [item.name, price, c.linh_thach]}
	var ctx := _shop_ctx(item, _db.get_record("places", place_id))
	if ctx.is_empty():
		c.linh_thach -= price
	else:
		_book_trade(c, ctx, float(_items.value_of(item)), price, true)
		item["origin_market"] = str(ctx.market)   # Formula G: a shop's item carries its market
	var bought_id: String = item_id
	if int(item.get("qty", 1)) > 1:
		item["qty"] = int(item.qty) - 1
		var copy: Dictionary = item.duplicate(true)
		copy.erase("id")
		copy["qty"] = 1
		copy["owner_id"] = c.id
		bought_id = add_or_merge(c, copy)
	else:
		_db.set_owner(item, c.id)
		if ItemFactory.is_stackable(item):
			_db.remove("items", item_id)
			item.erase("id")
			bought_id = add_or_merge(c, item)
	return {"ok": true, "message": "Bought %s for %d linh thạch." % [item.name, price], "item_id": bought_id}


## Sells one unit of an owned item at a market place. Returns {ok, message}.
func sell(c: Character, sheet: StatSheet, place_id: String, item_id: String) -> Dictionary:
	var place: Dictionary = _db.get_record("places", place_id)
	if not bool(place.get("market", false)):
		return {"ok": false, "message": "There is no market here."}
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or item.owner_id != c.id:
		return {"ok": false, "message": "You do not own %s." % item_id}
	if c.equipped.has(item_id):
		return {"ok": false, "message": "Unequip %s first." % item.name}
	if bool(item.get("bound", false)):
		return {"ok": false, "code": "bound_item", "message": "%s is bound and cannot be sold." % item.name}
	if item.kind == "herb" and int(item.get("plot", -1)) >= 0:
		return {"ok": false, "message": "Harvest %s before selling it." % item.name}
	var price: int = sell_price(c, sheet, item, place_id)
	var ctx := _shop_ctx(item, place)
	if ctx.is_empty():
		c.linh_thach += price
	else:
		# the commons pool pays (Formula H); a pool that cannot pay the whole price does not buy
		var pool: String = "pool:%s" % str(_db.get_record(WorldEconomy.TABLE, str(ctx.market)).sect_id)
		if MoneyLedger.new(_db, c).balance(pool) < float(price):
			return {"ok": false, "message": "The traders here cannot pay %d linh thạch for %s this season." % [price, item.name]}
		_book_trade(c, ctx, float(_items.value_of(item)), price, false)
	if int(item.get("qty", 1)) > 1:
		item["qty"] = int(item.qty) - 1
	else:
		_db.remove("items", item_id)
		if c.natal_item_id == item_id:
			Refinery.handle_natal_item_removed(_gd, c, item_id, false)
	return {"ok": true, "message": "Sold %s for %d linh thạch." % [item.name, price]}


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

## Carry weight of one item record (including stack `qty`; `storage` containers and planted herbs weigh 0).
static func item_weight(gd: GameData, item: Dictionary) -> int:
	var kind: String = str(item.get("kind", ""))
	if kind == "storage":
		return 0
	if kind == "herb" and int(item.get("plot", -1)) >= 0:
		return 0
	var qty: int = maxi(1, int(item.get("qty", 1)))
	if kind == "material":
		var mat: Dictionary = gd.material(str(item.get("template", "")))
		var uw: int = int(mat.get("weight", item.get("weight", 1)))
		return maxi(0, uw) * qty
	if item.has("weight"):
		return maxi(0, int(item.get("weight", 1))) * qty
	return qty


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
	var has_cap16: bool = caps.has(16)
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
