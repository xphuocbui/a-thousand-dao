class_name Alchemy
extends RefCounted
## Luyện đan: recipes consume aged linh thảo and produce đan dược whose quality depends
## on ingredient potency. Success rises with Đan Đạo level, Hỏa purity, alchemy_success
## and Ngộ tính; Khí vận can crit for extra yield. Practice levels Đan Đạo.
## Design: game-concept.md § Core Mechanics 3. Data: items_recipes.json (alchemy, recipes).
##
## Usage:
## [codeblock]
## var alch := Alchemy.new(gd, db, items)
## var plan: Dictionary = alch.find_ingredients(c, gd.recipe("tu_khi_dan"))
## var chance: Breakdown = alch.success_chance(c, sheet, gd.recipe("tu_khi_dan"))
## var result: Dictionary = alch.craft(c, sheet, rng, "tu_khi_dan")
## [/codeblock]

const SKILL := "dan_dao"

static var _herb_cache_gd_id: int = 0
static var _basic_by_el: Dictionary = {}
static var _is_basic_by_id: Dictionary = {}
static var _herb_els_by_id: Dictionary = {}

var _gd: GameData
var _db: WorldDB
var _items: ItemFactory


static func _ensure_herb_cache(gd: GameData) -> void:
	if gd == null:
		return
	var gid: int = gd.get_instance_id()
	if _herb_cache_gd_id == gid and is_same(instance_from_id(_herb_cache_gd_id), gd):
		return
	_herb_cache_gd_id = gid
	_basic_by_el = {}
	_is_basic_by_id = {}
	_herb_els_by_id = {}
	for h in gd.herbs():
		var hid: String = str(h.id)
		var els: Array = ItemFactory.herb_elements(h)
		var is_basic: bool = els.size() <= 1
		_is_basic_by_id[hid] = is_basic
		_herb_els_by_id[hid] = els
		if is_basic:
			var el: String = str(h.get("element", ""))
			if el != "" and not _basic_by_el.has(el):
				_basic_by_el[el] = hid


func _init(gd: GameData, db: WorldDB, items: ItemFactory) -> void:
	_gd = gd
	_db = db
	_items = items


## Success chance (percent) as a breakdown: the designed form shared with Realms Formula D and Character Stats rule 14.
## The base (100 - difficulty + Đan Đạo level + comprehension + Fire purity) sets the failure chance, and a positive
## alchemy_success (including `dan_lo` seat craft divider `+4 * (s + ln(1+R))`) divides it
## (`fail' = fail / (1 + alchemy_success / 100)`); clamped strictly to `[min_success, max_success]` (`[5.0, 95.0]`, Alchemy F1).
func success_chance(c: Character, sheet: StatSheet, recipe: Dictionary) -> Breakdown:
	var cfg: Dictionary = _gd.file("items_recipes").alchemy
	var fx: Dictionary = _gd.element_effects()
	var b := Breakdown.new("Luyện đan success %")
	b.base("100 - difficulty %d" % int(recipe.get("difficulty", 50)), 100.0 - float(recipe.get("difficulty", 50)))
	b.add("Đan Đạo level %d" % c.skill_level(SKILL), float(c.skill_level(SKILL)) * float(cfg.skill_success_per_level))
	b.add(
		"Hỏa purity %s" % LinhCan.fmt(c.linh_can.purity("hoa")),
		c.linh_can.purity("hoa") * float(fx.alchemy_success_per_purity)
	)
	b.add(
		"Ngộ tính %d" % int(sheet.effective("ngo_tinh", c)),
		sheet.effective("ngo_tinh", c) * float(cfg.ngo_tinh_success_per_point)
	)
	var gp_cb: Dictionary = (
		GreatProjects.seat_craft_bonus(_gd, _db, c, c.location_id, false) if (_db != null and c != null) else {}
	)
	var alch: float = maxf(0.0, sheet.total("alchemy_success") + float(gp_cb.get("craft_divider_pts", 0.0)))
	if alch > 0.0:
		var fail: float = maxf(0.0, 100.0 - b.total)
		b.add(
			"alchemy_success %+.0f divides the failure %.1f%% by %.2f" % [alch, fail, 1.0 + alch / 100.0],
			fail - fail / (1.0 + alch / 100.0)
		)
	b.clamp_to(float(cfg.min_success), float(cfg.max_success))
	return b


## Whether a recipe ingredient is a strict main herb {herb, min_age, qty} (breakthrough recipes) rather than an element
## value {element, value} (Alchemy rule 5).
static func is_herb_entry(ing: Dictionary) -> bool:
	return ing.has("herb")


## The basic herb of [param element] (Item Database catalogue): the herb a plan grows for an element value.
static func basic_herb(gd: GameData, element: String) -> String:
	if gd == null or element == "":
		return ""
	_ensure_herb_cache(gd)
	return str(_basic_by_el.get(element, ""))


## A herb's value at [param age] (Item Database Formula B): base_value x E.
static func value_at(gd: GameData, herb_id: String, age: float) -> float:
	return float(gd.herb(herb_id).get("base_value", 1)) * ItemFactory.equivalents_at(gd, herb_id, age)


## The value an ingredient needs: an element entry its value; a main herb qty x its value at min_age (for pill quality).
static func entry_need(gd: GameData, ing: Dictionary) -> float:
	return float(ing.qty) * value_at(gd, str(ing.herb), float(ing.min_age)) if is_herb_entry(ing) else float(ing.value)


## Short text for an ingredient: "2x Hoàng Tinh Sâm>=40y" or "Hỏa >= 11".
static func entry_label(gd: GameData, ing: Dictionary) -> String:
	return (
		"%dx %s>=%.0fy" % [int(ing.qty), gd.herb(str(ing.herb)).get("name", ing.herb), float(ing.min_age)]
		if is_herb_entry(ing)
		else "%s >= %.0f" % [gd.element_name(str(ing.element)), float(ing.value)]
	)


## Herb templates that can fill an ingredient: the main herb, or every herb listing the element.
static func entry_herbs(gd: GameData, ing: Dictionary) -> Array:
	return (
		[str(ing.herb)]
		if is_herb_entry(ing)
		else (
			gd
			. herbs()
			. filter(func(h): return ItemFactory.herb_elements(h).has(str(ing.element)))
			. map(func(h): return str(h.id))
		)
	)


## The ages of herbs one plot plan grows for an element value with the element's basic herb: the cheaper in
## herb-years of cycling mature herbs or growing one herb old (Formula B), for the Advisor's plot packing.
static func companion_ages(gd: GameData, element: String, value: float) -> Array:
	var hid: String = basic_herb(gd, element)
	if hid == "":
		return []
	var t: Dictionary = gd.herb(hid)
	var mature: float = maxf(float(t.get("mature_years", 1.0)), 1.0)
	var n: int = int(ceil(value / maxf(float(t.get("base_value", 1)), 1e-9) - 1e-9))
	var age: float = mature
	while value_at(gd, hid, age) < value - 1e-9 and age < 2000.0:
		age += 1.0
	if age < float(n) * mature:
		return [age]
	var cycle: Array = []
	cycle.resize(n)
	cycle.fill(mature)
	return cycle


## The value of an owned herb (Item Database Formula B).
func herb_value_of(item: Dictionary) -> float:
	return value_at(_gd, str(item.template), float(item.get("age", 0.0)))


## Picks herbs for each ingredient (Alchemy rule 5): a main herb takes qty herbs of that herb, each at least min_age
## (youngest qualifying first, never substituted); an element value takes unplanted herbs listing the element, basic
## herbs before multi-element ones and the youngest first, until their values reach it; a herb fills one ingredient
## and is never split. [param exclude_ids] skips item ids already reserved (e.g. for Cap #10 atomic dual-furnace craft).
## Returns {ok, items, missing, need, put} (need and put in value, for pill quality, F3).
func find_ingredients(c: Character, recipe: Dictionary, exclude_ids: Dictionary = {}) -> Dictionary:
	_ensure_herb_cache(_gd)
	var used: Dictionary = exclude_ids.duplicate()
	var chosen: Array = []
	var missing: Array = []
	var owned: Array = []
	var has_ex: bool = not exclude_ids.is_empty()
	for it in _db.items_of(c.id):
		if it.kind == "herb" and int(it.get("plot", -1)) < 0 and (not has_ex or not exclude_ids.has(it.id)):
			owned.append(it)
	owned.sort_custom(
		func(a, b): return float(a.age) < float(b.age) or (float(a.age) == float(b.age) and str(a.id) < str(b.id))
	)
	var need_tot: float = 0.0
	var put_tot: float = 0.0
	for ing in recipe.get("ingredients", []):
		if is_herb_entry(ing):
			need_tot += entry_need(_gd, ing)
			var got: int = 0
			var req_qty: int = int(ing.qty)
			var min_age: float = float(ing.min_age) - 1e-9
			for item in owned:
				if got >= req_qty:
					break
				if used.has(item.id) or item.template != ing.herb or float(item.age) < min_age:
					continue
				used[item.id] = true
				chosen.append(item.id)
				put_tot += herb_value_of(item)
				got += 1
			if got < req_qty:
				missing.append(
					(
						"%s >= %.0f năm: %d of %d"
						% [_gd.herb(ing.herb).get("name", ing.herb), float(ing.min_age), got, req_qty]
					)
				)
			continue
		var need: float = float(ing.value)
		need_tot += need
		var el: String = str(ing.element)
		var basic_pool: Array = []
		var multi_pool: Array = []
		for item in owned:
			if used.has(item.id):
				continue
			var tid: String = str(item.template)
			var els_v: Variant = item["elements"] if item.has("elements") else _herb_els_by_id.get(tid)
			if not ((els_v as Array).has(el) if els_v is Array else ItemFactory.herb_elements(_gd.herb(tid)).has(el)):
				continue
			var is_b_v: Variant = _is_basic_by_id.get(tid)
			if bool(is_b_v) if is_b_v != null else ItemFactory.is_basic_herb(_gd.herb(tid)):
				basic_pool.append(item)
			else:
				multi_pool.append(item)
		var have: float = 0.0
		var need_thr: float = need - 1e-9
		for pool in [basic_pool, multi_pool]:
			for item in pool:
				if have >= need_thr:
					break
				used[item.id] = true
				chosen.append(item.id)
				have += herb_value_of(item)
		put_tot += have
		if have < need_thr:
			missing.append("%s %.0f needed, %.0f held" % [_gd.element_name(el), need, have])
	return {"ok": missing.is_empty(), "items": chosen, "missing": missing, "need": need_tot, "put": put_tot}


## Whether [param recipe] is a breakthrough pill: it names a main herb (Alchemy rule 2).
static func is_breakthrough(recipe: Dictionary) -> bool:
	return Array(recipe.get("ingredients", [])).any(func(ing): return is_herb_entry(ing))


## Tier-scaled alchemy furnace fuel fraction from `items_recipes.json` (`alchemy.fuel_frac_by_tier`,
## falling back to scalar `alchemy.fuel_frac`: `0.05` T0-T1 -> `0.10` T2 -> `0.15` T3 -> `0.20` T4-T5).
static func fuel_frac_for_recipe(gd: GameData, recipe: Dictionary) -> float:
	if gd == null:
		return 0.0
	var alch_cfg: Dictionary = gd.file("items_recipes").get("alchemy", {}) as Dictionary
	var by_tier_v: Variant = alch_cfg.get("fuel_frac_by_tier", null)
	if by_tier_v is Array and not (by_tier_v as Array).is_empty():
		var arr: Array = by_tier_v as Array
		var tier_idx: int = clampi(CraftEconomy.tier_of(gd, float(recipe.get("price", 0))) - 1, 0, arr.size() - 1)
		return maxf(0.0, float(arr[tier_idx]))
	return maxf(0.0, float(alch_cfg.get("fuel_frac", 0.0)))


## Brew fuel (Alchemy F2): ceil(fuel_frac_for_recipe x price) linh thạch, burned on success or failure; a breakthrough pill burns
## none (rule 6, user decision 2026-11-22: fuel cost a poor Qi Refining life its Foundation pill).
## Pass [param c] to apply active `dan_lo` Master Kiln `fuel_mult_gp` (`>= 0.70`, min `1` LT).
func fuel(recipe: Dictionary, c: Character = null) -> int:
	if is_breakthrough(recipe):
		return 0
	var frac: float = fuel_frac_for_recipe(_gd, recipe)
	var base_f: int = int(ceil(frac * float(recipe.get("price", 0)) - 1e-6))
	if base_f <= 0 or c == null or _db == null or _db.count(GreatProjects.TABLE) == 0:
		return base_f
	var gp_cb: Dictionary = GreatProjects.seat_craft_bonus(_gd, _db, c, c.location_id, false)
	if bool(gp_cb.perk_active) and float(gp_cb.fuel_mult_gp) < 1.0:
		return maxi(1, int(ceil(float(base_f) * float(gp_cb.fuel_mult_gp) - 1e-6)))
	return base_f


## Quotes one craft attempt against [param available_lt] (defaults to `c.linh_thach`),
## accounting for Great Project `dan_lo` Master Kiln per-use fees vs regular fuel fallback (Codex GP13).
## Pure read-only (zero mutations).
func quote_attempt(c: Character, recipe: Dictionary, available_lt: int = -1) -> Dictionary:
	var purse: int = available_lt if available_lt >= 0 else (c.linh_thach if c != null else 0)
	var gp_cb: Dictionary = (
		GreatProjects.seat_craft_bonus(_gd, _db, c, c.location_id, false) if (_db != null and c != null) else {}
	)
	var gp_active: bool = bool(gp_cb.get("active", false))
	var gp_fee: int = int(gp_cb.get("fee", 0)) if gp_active else 0
	var fuel_lt: int = fuel(recipe, c)
	var use_gp_kiln: bool = gp_active and (gp_fee <= 0 or purse >= fuel_lt + gp_fee)
	if not use_gp_kiln and gp_fee > 0:
		fuel_lt = fuel(recipe, null)
	var eff_fee: int = gp_fee if use_gp_kiln else 0
	var total_lt: int = fuel_lt + eff_fee
	return {
		"ok": purse >= total_lt,
		"fuel": fuel_lt,
		"gp_fee": eff_fee,
		"total_lt": total_lt,
		"use_gp_kiln": use_gp_kiln,
		"gp_cb": gp_cb,
		"remaining_lt": purse - total_lt,
	}


## Quotes a sequential batch of craft attempts (e.g. Cap #10 dual-furnace brew) against a
## simulated remaining purse before consuming any ingredients or spirit stones (Codex GP13).
## Pure read-only (zero mutations).
func quote_batch(c: Character, recipes: Array, available_lt: int = -1) -> Dictionary:
	var start_purse: int = available_lt if available_lt >= 0 else (c.linh_thach if c != null else 0)
	var sim_purse: int = start_purse
	var total_fuel: int = 0
	var total_gp_fee: int = 0
	var total_lt: int = 0
	var attempts: Array = []
	for raw_r in recipes:
		var rec: Dictionary = raw_r as Dictionary if raw_r is Dictionary else _gd.recipe(str(raw_r))
		if rec.is_empty():
			return {
				"ok": false,
				"reason": "unknown_recipe",
				"failed_index": attempts.size(),
				"total_fuel": total_fuel,
				"total_gp_fee": total_gp_fee,
				"total_lt": total_lt,
				"available_lt": start_purse,
				"attempts": attempts,
			}
		var q: Dictionary = quote_attempt(c, rec, sim_purse)
		attempts.append(q)
		total_fuel += int(q.fuel)
		total_gp_fee += int(q.gp_fee)
		total_lt += int(q.total_lt)
		if not bool(q.ok):
			return {
				"ok": false,
				"reason": "insufficient_stones",
				"failed_index": attempts.size() - 1,
				"failed_recipe": str(rec.get("name", rec.get("id", ""))),
				"total_fuel": total_fuel,
				"total_gp_fee": total_gp_fee,
				"total_lt": total_lt,
				"available_lt": start_purse,
				"attempts": attempts,
			}
		sim_purse = int(q.remaining_lt)
	return {
		"ok": true,
		"reason": "",
		"total_fuel": total_fuel,
		"total_gp_fee": total_gp_fee,
		"total_lt": total_lt,
		"available_lt": start_purse,
		"remaining_lt": sim_purse,
		"attempts": attempts,
	}


## Crafts a recipe. Ingredients are consumed whether or not it succeeds.
## Returns {ok, success, message, chance, roll, pill_id, quality, yield, levels}.
func craft(c: Character, sheet: StatSheet, rng: RandomNumberGenerator, recipe_id: String) -> Dictionary:
	var cfg: Dictionary = _gd.file("items_recipes").alchemy
	var recipe: Dictionary = _gd.recipe(recipe_id)
	if recipe.is_empty():
		return {"ok": false, "message": "Unknown recipe '%s'." % recipe_id}
	if c.skill_level(SKILL) + 1 < int(recipe.min_level):
		return {
			"ok": false,
			"message":
			(
				"%s needs Đan Đạo level %d (you have %d; level 0 can attempt level-1 recipes)."
				% [recipe.name, int(recipe.min_level), c.skill_level(SKILL)]
			)
		}
	var plan: Dictionary = find_ingredients(c, recipe)
	if not plan.ok:
		return {"ok": false, "message": "Missing: %s" % ", ".join(plan.missing)}
	var aq: Dictionary = quote_attempt(c, recipe)
	var gp_cb: Dictionary = Dictionary(aq.get("gp_cb", {}))
	var gp_fee: int = int(aq.get("gp_fee", 0))
	var fuel_lt: int = int(aq.get("fuel", 0))
	var use_gp_kiln: bool = bool(aq.get("use_gp_kiln", false))
	if not bool(aq.get("ok", false)):
		return {
			"ok": false,
			"message":
			(
				"Lighting the cauldron for %s costs %d linh thạch of fuel; you have %d."
				% [recipe.name, fuel_lt, c.linh_thach]
			)
		}
	var paid_gp_fee: int = 0
	if use_gp_kiln and gp_fee > 0:
		var fres: Dictionary = GreatProjects.charge_per_use_perk_fee(_gd, _db, c, c.location_id, "dan_lo", true)
		if bool(fres.ok):
			paid_gp_fee = int(fres.paid)
	if fuel_lt > 0:
		MoneyLedger.player_pay(_db, c, "", fuel_lt, "craft_fuel")
	for iid in plan.items:
		_db.remove("items", iid)
	var potency: float = (
		float(plan.put) / maxf(float(plan.need), 1e-9)
		+ (float(gp_cb.get("alchemy_rho_bonus", 0.0)) if use_gp_kiln else 0.0)
	)
	var chance: float = success_chance(c, sheet, recipe).total
	var roll: float = rng.randf() * 100.0
	var out := {
		"ok": true,
		"success": roll < chance,
		"chance": chance,
		"roll": roll,
		"pill_id": "",
		"quality": 0,
		"yield": 0,
		"levels": 0,
		"fuel": fuel_lt,
		"gp_fee": paid_gp_fee,
		"potency": potency
	}
	if out.success:
		var quality: int = 0
		var thresholds: Array = cfg.quality_grade_thresholds
		for q in thresholds.size():
			if potency >= float(thresholds[q]):
				quality = q
		var amount: int = int(recipe.yield) + int(sheet.total("alchemy_yield"))
		var crit: bool = rng.randf() < sheet.effective("khi_van", c) * float(cfg.khi_van_crit_per_point) / 100.0
		if crit:
			amount += int(cfg.crit_extra_yield)
		out.pill_id = add_pills(c, recipe_id, quality, amount)
		out.quality = quality
		out["yield"] = amount
		out.levels = c.add_skill_xp(SKILL, float(recipe.xp), float(cfg.xp_per_level), int(cfg.max_level))
		out.message = (
			"Success (%.0f%% vs roll %.0f): %d x %s, phẩm %d%s."
			% [chance, roll, amount, recipe.name, quality, " — Khí vận crit!" if crit else ""]
		)
	else:
		out.levels = c.add_skill_xp(
			SKILL, float(recipe.xp) * float(cfg.fail_xp_fraction), float(cfg.xp_per_level), int(cfg.max_level)
		)
		out.message = "Failed (%.0f%% vs roll %.0f): the cauldron cracks; the herbs are ash." % [chance, roll]
		if c.has_capability(11) and rng.randf() < float(_gd.capability(11).params.chance):
			out.pill_id = add_pills(c, str(cfg.mutated_pill), 0, 1)
			out.message += " Dị Đan Hóa Sinh: a strange pill forms in the ash."
	if out.levels > 0:
		out.message += " Đan Đạo rises to level %d." % c.skill_level(SKILL)
	return out


## Adds pills to the character, merging with an existing stack matching canonical ItemFactory.stack_key
## and provenance fields (never merging into reserved, bound, origin_market, crafted_season, shelf_origin,
## or auction_bought_s stacks).
func add_pills(c: Character, recipe_id: String, quality: int, qty: int) -> String:
	var p: Dictionary = _items.pill(recipe_id, quality, qty)
	p["owner_id"] = c.id
	var key: Array = ItemFactory.stack_key(p)
	for item in _db.items_of(c.id):
		if (
			ItemFactory.stack_key(item) != key
			or item.get("crafted_season", null) != null
			or bool(item.get("shelf_origin", false))
			or item.get("auction_bought_s", null) != null
		):
			continue
		item["qty"] = int(item.get("qty", 1)) + qty
		return item.id
	return _db.add("items", p)
