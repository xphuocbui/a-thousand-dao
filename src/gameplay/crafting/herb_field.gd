class_name HerbField
extends RefCounted
## Linh điền: the plots in a cultivator's động phủ where linh thảo age. Herbs are items
## in the WorldDB with a `plot` index (>= 0 while planted). Planted herbs age every season
## at a rate set by Mộc purity and herb_growth_pct, so long-term planning matters
## (pillar: Every Season Counts). Data: session_actions.json (field), items_herbs.json.
##
## Usage:
## [codeblock]
## var field := HerbField.new(gd, db, items)
## var r: Dictionary = field.plant_seed(c, sheet, "hoang_tinh_sam")
## field.grow(c, sheet, 4)              # one year
## var h: Dictionary = field.harvest(c, 0)
## [/codeblock]

var _gd: GameData
var _db: WorldDB
var _items: ItemFactory


func _init(gd: GameData, db: WorldDB, items: ItemFactory) -> void:
	_gd = gd
	_db = db
	_items = items


## Number of plots available to this character.
func plot_count(c: Character, sheet: StatSheet) -> int:
	return int(CharacterRules.field_plots(c, _gd, sheet).total)


## Herbs currently planted, as a Dictionary plot -> item record.
func planted(c: Character) -> Dictionary:
	var out: Dictionary = {}
	for item in _db.items_of(c.id):
		if item.kind == "herb" and int(item.get("plot", -1)) >= 0:
			out[int(item.plot)] = item
	return out


## First free plot index, or -1.
func free_plot(c: Character, sheet: StatSheet) -> int:
	var used: Dictionary = planted(c)
	for i in plot_count(c, sheet):
		if not used.has(i):
			return i
	return -1


## True when [param plot] exceeds the character's current active plot count (Frozen/Locked, Spirit Herbs Rule 3).
func is_plot_frozen(c: Character, sheet: StatSheet, plot: int) -> bool:
	return plot < 0 or plot >= plot_count(c, sheet)


## Herb templates whose seeds can be bought at a realm: the five basic herbs at every realm, a multi-element herb
## only up to seed_rarity_by_realm (Spirit Herbs rule 5, herb element rework 2026-11-21).
func seed_catalog(realm_index: int = 0) -> Array:
	var arr: Array = Array(_gd.session().field.seed_rarity_by_realm)
	if arr.is_empty():
		return []
	var max_r: int = int(arr[clampi(realm_index, 0, arr.size() - 1)])
	return _gd.herbs().filter(func(h): return ItemFactory.is_basic_herb(h) or int(h.rarity) <= max_r)


## W2 strict realm-rarity seed gate: returns true iff [param herb_id] exists and is either one of the
## five basic herbs or has rarity `<= seed_rarity_by_realm[realm_index]` (matching [method seed_catalog]). Read-only.
func is_seed_allowed_at_realm(herb_id: String, realm_index: int) -> bool:
	var t: Dictionary = _gd.herb(herb_id)
	if t.is_empty():
		return false
	var arr: Array = Array(_gd.session().field.seed_rarity_by_realm)
	if arr.is_empty():
		return false
	if ItemFactory.is_basic_herb(t):
		return true
	var max_r: int = int(arr[clampi(realm_index, 0, arr.size() - 1)])
	return int(t.get("rarity", 99)) <= max_r


## W2 open-home-market gate for seed purchases: returns `{ok, reason, message}` checking that the home
## market (the home place itself when `market == true`, or the home region's great-sect market for a
## wilderness cave abode) is open, non-destroyed, and not embargoed to [param c]. Read-only.
func home_market_access(c: Character, market_svc: Market = null) -> Dictionary:
	if c == null or _db == null or c.home_id == "":
		return {"ok": false, "reason": "no_market", "message": "No home market is available for seed purchases."}
	var home: Dictionary = _db.get_record("places", c.home_id)
	if home.is_empty():
		return {"ok": false, "reason": "no_market", "message": "No home market is available for seed purchases."}
	if bool(home.get("destroyed", false)) or (home.has("destroyed_year") and home.get("destroyed_year", null) != null):
		return {"ok": false, "reason": "market_closed", "message": "Your home market has been destroyed."}
	if bool(home.get("closed", false)):
		return {"ok": false, "reason": "market_closed", "message": "Your home market is closed."}
	var m_svc: Market = market_svc if market_svc != null else Market.new(_gd, _db, _items)
	if bool(home.get("market", false)):
		return m_svc.market_access_check(c.home_id, c.sect_id)
	var is_abode: bool = str(home.get("kind", "")) == "abode" or str(home.get("type", "")) == "dong_phu"
	if not is_abode:
		return {"ok": false, "reason": "no_market", "message": "Your home place has no open market for seed purchases."}
	# Wilderness cave abode: seeds come from the region's open great-sect commons market (Spirit Herbs Rule 5).
	if _db.count(WorldEconomy.TABLE) <= 0:
		return {"ok": false, "reason": "no_market", "message": "No regional home market is available for seed purchases."}
	var reg: Dictionary = _db.get_record("regions", str(home.get("region_id", "")))
	var mid: String = WorldEconomy.market_of_region(_db, reg)
	if mid == "":
		return {"ok": false, "reason": "no_market", "message": "No open regional market serves your cave abode."}
	var m_rec: Dictionary = _db.get_record(WorldEconomy.TABLE, mid)
	var m_sid: String = str(m_rec.get("sect_id", ""))
	if m_sid == "":
		return {"ok": false, "reason": "market_closed", "message": "Regional home market is closed."}
	var sect: Dictionary = _db.get_record("sects", m_sid)
	if sect.is_empty() or str(sect.get("status", "active")) != "active":
		return {"ok": false, "reason": "market_closed", "message": "Regional home market is closed."}
	if int(sect.get("dials", {}).get("openness", 2)) <= 0 and (c.sect_id == "" or c.sect_id != m_sid):
		return {"ok": false, "reason": "market_embargoed", "message": "Regional home market is embargoed to outsiders."}
	var hq_id: String = str(sect.get("hq_place_id", ""))
	if hq_id != "":
		var hq_p: Dictionary = _db.get_record("places", hq_id)
		if bool(hq_p.get("destroyed", false)) or (hq_p.has("destroyed_year") and hq_p.get("destroyed_year", null) != null) or bool(hq_p.get("closed", false)):
			return {"ok": false, "reason": "market_closed", "message": "Regional home market is closed."}
	return {"ok": true, "reason": "", "message": ""}


## Buys a seed and plants it. Pass [param plot_override] >= 0 to target a specific free plot.
## Returns {ok, message, item_id, plot}.
func plant_seed(c: Character, sheet: StatSheet, herb_id: String, plot_override: int = -1) -> Dictionary:
	var t: Dictionary = _gd.herb(herb_id)
	if t.is_empty():
		return {"ok": false, "message": "Unknown herb '%s'." % herb_id}
	if not seed_catalog(c.realm_index).has(t):
		return {"ok": false, "message": "%s seeds are too rare to buy; find a living plant and transplant it." % t.name}
	var check: Dictionary = _can_work(c, sheet, plot_override)
	if not check.ok:
		return check
	var hf: Dictionary = HerbFit.fit(_gd, t, _db.get_record("places", c.home_id), _db)
	if not bool(hf.plantable):
		return {"ok": false, "message": "%s cannot grow here (fit %.2f, %s): %s." % [t.name, float(hf.fit), hf.label, "; ".join(PackedStringArray(hf.lines))]}
	var price: int = int(t.seed_price)
	if c.linh_thach < price:
		return {"ok": false, "message": "A %s seed costs %d linh thạch; you have %d." % [t.name, price, c.linh_thach]}
	MoneyLedger.player_pay(_db, c, "pool:%s" % MoneyLedger.market_sect_of(_db, str(c.home_id)), price, "seeds")   # bought from the commons
	var item: Dictionary = _items.herb(herb_id, 0.0)
	item["owner_id"] = c.id
	item["plot"] = check.plot
	var iid: String = _db.add("items", item)
	return {"ok": true, "message": "Planted %s in plot %d (-%d linh thạch)." % [t.name, check.plot, price], "item_id": iid, "plot": int(check.plot)}


## Transplants an owned herb item into a free plot (keeps its age). Pass [param plot_override] >= 0 to target a specific free plot.
func transplant(c: Character, sheet: StatSheet, item_id: String, plot_override: int = -1) -> Dictionary:
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or item.owner_id != c.id or item.kind != "herb":
		return {"ok": false, "message": "You do not own a herb %s." % item_id}
	if int(item.get("plot", -1)) >= 0:
		return {"ok": false, "message": "%s is already planted." % item.name}
	var check: Dictionary = _can_work(c, sheet, plot_override)
	if not check.ok:
		return check
	var hf: Dictionary = HerbFit.fit(_gd, _gd.herb(str(item.get("template", ""))), _db.get_record("places", c.home_id), _db)
	if not bool(hf.plantable):
		return {"ok": false, "message": "%s cannot grow here (fit %.2f, %s): %s." % [item.name, float(hf.fit), hf.label, "; ".join(PackedStringArray(hf.lines))]}
	item["plot"] = check.plot
	return {"ok": true, "message": "Transplanted %s (%.1f năm) into plot %d." % [item.name, float(item.age), check.plot], "item_id": item_id, "plot": int(check.plot)}


## Harvests the herb in a plot into the inventory. Returns {ok, message, item_id}.
func harvest(c: Character, plot: int) -> Dictionary:
	var p: Dictionary = planted(c)
	if not p.has(plot):
		return {"ok": false, "message": "Plot %d is empty." % plot}
	if bool(_gd.session().field.must_be_home) and c.location_id != c.home_id and not c.has_capability(14):
		return {"ok": false, "message": "You must be at your động phủ to harvest."}
	var item: Dictionary = p[plot]
	item["plot"] = -1
	if _db.count(WorldEconomy.TABLE) > 0:   # Regional Economy Formula G: a harvested herb is tagged with its home's market
		item["origin_market"] = WorldEconomy.market_of_region(_db, _db.get_record("regions", str(_db.get_record("places", c.home_id).get("region_id", ""))))
	return {"ok": true, "message": "Harvested %s." % _items.describe(item), "item_id": item.id}


## Ages every non-Frozen planted herb by [param seasons] (Spirit Herbs Rules 3 & 6). Returns the growth multiplier used.
## Holding Spirit Garden (`#6496`) grants each planted herb 1 extra season of growth once per growth cycle so it ripens
## 1 season sooner without allowing harvest/re-transplant infinite-aging exploits.
func grow(c: Character, sheet: StatSheet, seasons: int) -> float:
	var mult: float = maxf(0.0, CharacterRules.herb_growth(c, _gd, sheet).total)
	var spy: int = maxi(1, int(_gd.cultivation_rules().seasons_per_year))
	var years: float = float(seasons) / float(spy) * mult
	var home: Dictionary = _db.get_record("places", c.home_id)
	var max_plots: int = plot_count(c, sheet)
	var has_sg: bool = seasons > 0 and mult > 0.0 and BeastKeeper.has_spirit_garden(c, _gd, sheet)
	# `linh_dien` Century Terrace Microclimate multiplies Δage directly by 1 + A_cap (< 1.10), never via hgp.
	var gp_age_mult: float = float(GreatProjects.private_field_age_mult(_gd, _db, c, c.home_id).mult)
	var pl: Dictionary = planted(c)
	for plot_idx in pl.keys():
		if int(plot_idx) < 0 or int(plot_idx) >= max_plots:
			continue   # Frozen plot (plot >= plot_count) does not age (Spirit Herbs Rule 6)
		var item: Dictionary = pl[plot_idx]
		# Travel & Map Formula G: growth at g_max x fit on the field's ground (x1 where the ground has no qi)
		var fg: float = maxf(0.0, float(HerbFit.fit(_gd, _gd.herb(str(item.get("template", ""))), home, _db).growth))
		var eff_years: float = years
		if has_sg and fg > 0.0 and not bool(item.get("spirit_garden_applied", false)):
			eff_years = float(seasons + 1) / float(spy) * mult
			item["spirit_garden_applied"] = true
		item["age"] = float(item.age) + eff_years * fg * gp_age_mult
	if c.has_capability(12):
		var rate: float = maxf(0.0, float(_gd.capability(12).params.rate))
		for item in _db.items_of(c.id):
			if item.kind == "herb" and int(item.get("plot", -1)) < 0:
				item["age"] = float(item.age) + years * rate
	return mult


## Years until a planted herb reaches [param target_age] at the current growth rate and home climate fit.
## Reflects Spirit Garden's (`#6496`) 1-season faster ripening while uncredited.
## Returns `INF` when growth or fit_growth is zero or the plot is Frozen.
func years_until(c: Character, sheet: StatSheet, item: Dictionary, target_age: float) -> float:
	var rem: float = maxf(target_age - float(item.get("age", 0.0)), 0.0)
	if rem <= 0.0:
		return 0.0
	var plot_idx: int = int(item.get("plot", -1))
	if plot_idx >= 0 and plot_idx >= plot_count(c, sheet):
		return INF
	var mult: float = maxf(0.0, CharacterRules.herb_growth(c, _gd, sheet).total)
	var home: Dictionary = _db.get_record("places", c.home_id)
	var fg: float = maxf(0.0, float(HerbFit.fit(_gd, _gd.herb(str(item.get("template", ""))), home, _db).growth))
	var gp_age_mult: float = float(GreatProjects.private_field_age_mult(_gd, _db, c, c.home_id).mult)
	var eff: float = mult * fg * gp_age_mult
	if eff <= 0.0:
		return INF
	var raw_years: float = rem / eff
	if plot_idx >= 0 and not bool(item.get("spirit_garden_applied", false)) and BeastKeeper.has_spirit_garden(c, _gd, sheet):
		var spy: int = maxi(1, int(_gd.cultivation_rules().seasons_per_year))
		return maxf(0.0, raw_years - 1.0 / float(spy))
	return raw_years


func _can_work(c: Character, sheet: StatSheet, plot_override: int = -1) -> Dictionary:
	if bool(_gd.session().field.must_be_home) and c.location_id != c.home_id and not c.has_capability(14):
		return {"ok": false, "message": "You must be at your động phủ (home) to tend the field."}
	if plot_override >= 0:
		var n: int = plot_count(c, sheet)
		if plot_override >= n:
			return {"ok": false, "message": "Plot %d is out of range (only %d active plot(s))." % [plot_override, n]}
		if planted(c).has(plot_override):
			return {"ok": false, "message": "Plot %d is already occupied." % plot_override}
		return {"ok": true, "plot": plot_override}
	var plot: int = free_plot(c, sheet)
	if plot == -1:
		return {"ok": false, "message": "All %d plots are in use." % plot_count(c, sheet)}
	return {"ok": true, "plot": plot}
