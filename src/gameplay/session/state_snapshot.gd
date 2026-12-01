class_name StateSnapshot
extends RefCounted
## Captures the player-facing numbers of a [GameSession] so a frontend can show what an
## action changed ("Tu vi 14 → 28 · Linh thạch 44 → 39 · gained Trúc Cơ Đan").
## A handful of fields plus the player's item names. With Power Rankings on, the power is the power number, and
## reading it after a build change runs the player's panel once (Power Rankings Edge Cases), about 0.1–0.5 s.
##
## Usage:
## [codeblock]
## var before: Dictionary = StateSnapshot.take(session)
## session.cultivate(4)
## for ch in StateSnapshot.diff(before, StateSnapshot.take(session), session.gd):
##     print(ch.text)
## [/codeblock]


const _InsectColonyKeeper := preload("res://src/gameplay/character/insect_colony_keeper.gd")


## Read-only HUD / window guard and v2 companion summary snapshot (design/ux/beasts-window.md §8, ADR-0006).
## Pure-peek: never mutates [param s], `WorldDB`, `Character`, or `rng`. Returns fail-closed defaults if no life is active.
static func of(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {
			"look_only": true,
			"event_waiting": false,
			"focus_yield_share": 0.0,
			"playthrough_status": KarmicRules.STATUS_ENDED,
			"life_over": true,
			"beast_count": 0,
			"colony_count": 0,
			"companion_feed_lt": 0,
			"companion_overloaded": false,
			"companion_injured": false,
			"companion_unfed": false,
			"companions": {
				"beast_count": 0,
				"colony_count": 0,
				"active_beast_count": 0,
				"deployed_colony_count": 0,
				"beast_feed_lt": 0,
				"colony_feed_lt": 0,
				"seasonal_feed_lt": 0,
				"colony_diet_value": 0,
				"overloaded": false,
				"any_injured": false,
				"any_unfed_risk": false,
				"any_disobedient": false,
				"has_natal": false,
			},
		}
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var event_wait: bool = s.has_pending_event() or s.has_pending_mercy()
	var is_over: bool = bool(s.life_over or not c.alive)
	var status: String = str(s.playthrough_status)
	var look_only: bool = event_wait or is_over or status != KarmicRules.STATUS_ACTIVE
	var fshare: float = InteractionRules.focus_yield_share(s.season_time_used)

	var bk: BeastKeeper = s.beasts if s.beasts != null else BeastKeeper.new(gd, db)
	var ck: _InsectColonyKeeper = s.colonies if s.colonies != null else _InsectColonyKeeper.new(gd, db)
	var living_beasts: Array = bk.owned(c)
	var beast_count: int = living_beasts.size()
	var colony_count: int = c.insect_colonies.size()
	var active_beast_count: int = 0
	var deployed_colony_count: int = 0
	var beast_feed_lt: int = 0
	var colony_feed_lt: int = 0
	var colony_diet_value: int = 0
	var any_injured: bool = false
	var any_disobedient: bool = false
	var any_unfed_risk: bool = false
	var has_natal: bool = false

	# Simulate remaining purse in exact Step 13b payment order (Natal -> other beasts -> colonies) without mutation.
	var remaining_lt: int = c.linh_thach
	for pass_natal in [true, false]:
		for raw_b in living_beasts:
			var b: Dictionary = raw_b as Dictionary
			if bool(b.get("is_natal", false)) != pass_natal:
				continue
			if pass_natal:
				has_natal = true
			if bool(b.get("active_in_combat", true)):
				active_beast_count += 1
			if int(b.get("injured_seasons", 0)) > 0:
				any_injured = true
			if int(b.get("loyalty", 0)) < BeastKeeper.loyalty_min_for(gd, c.realm_index, b):
				any_disobedient = true
			if not bool(b.get("hatched_this_season", false)):
				var bill: int = bk.beast_feed_season(c, b)
				beast_feed_lt += bill
				if remaining_lt >= bill:
					remaining_lt -= bill
				else:
					any_unfed_risk = true

	var overloaded: bool = false
	if colony_count > 0:
		var sh: StatSheet = s.sheet()
		var trim: Dictionary = ck.evaluate_overload_trim(c, sh)
		overloaded = bool(trim.get("overloaded", false))
		for raw_col in c.insect_colonies:
			if not (raw_col is Dictionary):
				continue
			var col: Dictionary = raw_col as Dictionary
			var mode: String = str(col.get("mode", "maintain"))
			if mode != "dormant" and int(col.get("deploy_count", 0)) > 0:
				deployed_colony_count += 1
			if mode == "dormant" or bool(col.get("hatched_this_season", false)) or bool(col.get("evolved_this_season", false)):
				continue
			var prepaid: int = maxi(0, int(col.get("prepaid_feed_lt", 0)))
			if mode == "maintain":
				var due_m: int = maxi(0, ck.maintain_feed(c, col) - prepaid)
				colony_feed_lt += due_m
				if remaining_lt >= due_m:
					remaining_lt -= due_m
				else:
					any_unfed_risk = true
			else:
				var plan: Dictionary = ck.plan_auto_feed(c, col)
				var due_b: int = int(plan.get("stone_due", 0))
				colony_feed_lt += due_b
				colony_diet_value += int(plan.get("v_diet_season", 0))
				var shortfall: float = float(plan.get("shortfall", 0.0))
				var can_cover_diet: bool = shortfall <= 1e-9 or bool(col.get("stone_substitute", false))
				if can_cover_diet and remaining_lt >= due_b:
					remaining_lt -= due_b
				else:
					any_unfed_risk = true

	var total_feed_lt: int = beast_feed_lt + colony_feed_lt
	return {
		"look_only": look_only,
		"event_waiting": event_wait,
		"focus_yield_share": fshare,
		"playthrough_status": status,
		"life_over": is_over,
		"beast_count": beast_count,
		"colony_count": colony_count,
		"companion_feed_lt": total_feed_lt,
		"companion_overloaded": overloaded,
		"companion_injured": any_injured,
		"companion_unfed": any_unfed_risk,
		"companions": {
			"beast_count": beast_count,
			"colony_count": colony_count,
			"active_beast_count": active_beast_count,
			"deployed_colony_count": deployed_colony_count,
			"beast_feed_lt": beast_feed_lt,
			"colony_feed_lt": colony_feed_lt,
			"seasonal_feed_lt": total_feed_lt,
			"colony_diet_value": colony_diet_value,
			"overloaded": overloaded,
			"any_injured": any_injured,
			"any_unfed_risk": any_unfed_risk,
			"any_disobedient": any_disobedient,
			"has_natal": has_natal,
		},
	}.duplicate(true)


## Snapshot of the player's state, or {} when no life is in progress.
static func take(s: GameSession) -> Dictionary:
	if s == null or s.player == null:
		return {}
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var items: Dictionary = {}
	for it in s.db.items_of(c.id):
		if it.kind == "herb" and int(it.get("plot", -1)) >= 0:
			continue
		items[it.id] = {"name": str(it.name), "qty": int(it.get("qty", 1))}
	var skills: Dictionary = {}
	for k in c.skills.keys():
		skills[k] = c.skill_level(k)
	var p_info: Dictionary = s.player_power()
	var p_val: float = float(p_info.get("value", -1.0))
	return {
		"name": c.name, "player_name": c.name, "player_id": c.id, "playthrough_status": str(s.playthrough_status),
		"year": s.year, "season": s.season,
		"realm_index": c.realm_index, "stage": c.stage, "level": c.level, "realm_label": s.gd.realm_label(c.realm_index, c.stage),
		"tu_vi": c.tu_vi, "age": c.age, "lifespan": CultivationRules.lifespan(c, s.gd, sh).total,
		"linh_thach": c.linh_thach, "vitality": c.vitality, "dan_doc": c.dan_doc, "tam_ma": c.tam_ma,
		"tree_points": c.tree_points, "tree_nodes": c.tree_nodes.size(),
		"power": p_val, "power_rated": p_val >= 0.0, "power_provisional": bool(p_info.get("provisional", false)),
		"power_label": "Power" if s.ratings_on() else "Chiến lực", "location_id": c.location_id,
		"location": str(s.db.get_record("places", c.location_id).get("name", "")),
		"items": items, "skills": skills, "alive": c.alive,
	}


## Changes from [param a] to [param b]: [{key, from, to, text}], in reading order.
static func diff(a: Dictionary, b: Dictionary, gd: GameData) -> Array:
	var out: Array = []
	if a.is_empty() or b.is_empty():
		return out
	if int(b.year) != int(a.year) or int(b.season) != int(a.season):
		var seasons: int = (int(b.year) - int(a.year)) * int(gd.cultivation_rules().seasons_per_year) + int(b.season) - int(a.season)
		out.append(_c("time", seasons, seasons, "%s passed" % _duration(seasons, gd)))
	if int(b.realm_index) != int(a.realm_index) or int(b.stage) != int(a.stage):
		out.append(_c("realm", a.realm_label, b.realm_label, "%s → %s" % [a.realm_label, b.realm_label]))
	elif int(b.level) != int(a.level):
		out.append(_c("realm", int(a.level), int(b.level), "Level %d → %d" % [int(a.level), int(b.level)]))
	elif _moved(a.tu_vi, b.tu_vi):
		out.append(_num("tu_vi", "Tu vi", float(a.tu_vi), float(b.tu_vi)))
	if _moved(a.lifespan, b.lifespan):
		out.append(_num("lifespan", "Thọ nguyên", float(a.lifespan), float(b.lifespan)))
	if int(b.linh_thach) != int(a.linh_thach):
		out.append(_num("linh_thach", "Linh thạch", float(a.linh_thach), float(b.linh_thach)))
	if _moved(float(a.vitality) * 100.0, float(b.vitality) * 100.0):
		out.append(_c("vitality", a.vitality, b.vitality, "Khí huyết %d%% → %d%%" % [int(roundf(float(a.vitality) * 100.0)), int(roundf(float(b.vitality) * 100.0))]))
	for k in [["dan_doc", "Đan độc"], ["tam_ma", "Tâm ma"]]:
		if _moved(a[k[0]], b[k[0]]):
			out.append(_num(k[0], k[1], float(a[k[0]]), float(b[k[0]])))
	if int(b.tree_points) != int(a.tree_points):
		out.append(_num("tree_points", "Đạo Đồ points", float(a.tree_points), float(b.tree_points)))
	if int(b.tree_nodes) != int(a.tree_nodes):
		out.append(_num("tree_nodes", "Open đạo văn", float(a.tree_nodes), float(b.tree_nodes)))
	var pow_a: int = roundi(float(a.get("power", -1.0)))
	var pow_b: int = roundi(float(b.get("power", -1.0)))
	if pow_a < 0 and pow_b >= 0:
		out.append({
			"key": "power_rated",
			"from": -1,
			"to": pow_b,
			"delta": 0,
			"label_key": "delta.power.rated",
			"params": {"rating": pow_b},
			"tone": "neutral",
			"text": "Rated: %d" % pow_b,
		})
	elif pow_a >= 0 and pow_b >= 0 and _moved(a.power, b.power):
		var d_pow: int = pow_b - pow_a
		var p_entry: Dictionary = _num("power", str(b.get("power_label", "Chiến lực")), float(a.power), float(b.power))
		p_entry["tone"] = "gain" if d_pow > 0 else "loss"
		out.append(p_entry)
	if str(b.location_id) != str(a.location_id):
		out.append(_c("location", a.location, b.location, "%s → %s" % [a.location, b.location]))
	for k in b.skills.keys():
		if int(b.skills[k]) != int(a.skills.get(k, 0)):
			out.append(_c("skill_" + str(k), a.skills.get(k, 0), b.skills[k], "%s level %d → %d" % [k, int(a.skills.get(k, 0)), int(b.skills[k])]))
	var gained: PackedStringArray = []
	var lost: PackedStringArray = []
	for id in b.items.keys():
		var before: int = int(a.items[id].qty) if a.items.has(id) else 0
		if int(b.items[id].qty) > before:
			gained.append(_item_text(b.items[id].name, int(b.items[id].qty) - before))
		elif int(b.items[id].qty) < before:
			lost.append(_item_text(b.items[id].name, before - int(b.items[id].qty)))
	for id in a.items.keys():
		if not b.items.has(id):
			lost.append(_item_text(a.items[id].name, int(a.items[id].qty)))
	if not gained.is_empty():
		out.append(_c("items_gained", "", "", "+ " + ", ".join(gained)))
	if not lost.is_empty():
		out.append(_c("items_lost", "", "", "− " + ", ".join(lost)))
	if bool(a.alive) and not bool(b.alive):
		out.append(_c("alive", true, false, "DEATH"))
	return out


## True when the value changed as displayed (rounded to whole numbers).
static func _moved(from: Variant, to: Variant) -> bool:
	return roundi(float(from)) != roundi(float(to))


static func _duration(seasons: int, gd: GameData) -> String:
	var per_year: int = int(gd.cultivation_rules().seasons_per_year)
	if seasons % per_year == 0:
		return "%d year%s" % [seasons / per_year, "" if seasons / per_year == 1 else "s"]
	if seasons < per_year:
		return "%d season%s" % [seasons, "" if seasons == 1 else "s"]
	return "%.2f years" % (float(seasons) / float(per_year))


static func _item_text(item_name: String, qty: int) -> String:
	return item_name if qty == 1 else "%s ×%d" % [item_name, qty]


static func _num(key: String, label: String, from: float, to: float) -> Dictionary:
	var d: int = roundi(to) - roundi(from)
	var entry: Dictionary = _c(key, from, to, "%s %s → %s (%+d)" % [label, _fmt(from), _fmt(to), d])
	entry["delta"] = d
	return entry


static func _fmt(v: float) -> String:
	return str(int(roundf(v)))


static func _c(key: String, from: Variant, to: Variant, text: String) -> Dictionary:
	return {"key": key, "from": from, "to": to, "text": text}
