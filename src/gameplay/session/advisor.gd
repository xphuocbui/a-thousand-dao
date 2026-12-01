class_name Advisor
extends RefCounted
## Reads a [GameSession] and says what matters now: dangers (thọ nguyên, khí huyết,
## đan độc, tâm ma), the concrete path to the next breakthrough (which pill, which herbs,
## how many years), unspent Đạo Đồ points, craftable pills, idle pháp bảo, empty plots.
## Read-only: it never changes the session. Any frontend can show the result (the debug
## terminal's menu and HUD today, a Godot HUD later). Thresholds: session_advisor.json.
##
## A goal is {id, severity, text, command, action}: severity is "urgent", "warn", "goal" or
## "tip"; command is a terminal-style command that acts on it ("" when nothing can be done
## now); action is a short label for that command ("Plant Hoàng Tinh Sâm (15 LT)").
## An action is {label, command, group} for a menu.
##
## Usage:
## [codeblock]
## for g in Advisor.goals(session):
##     print("%s: %s" % [g.severity, g.text])
## var odds: Dictionary = Advisor.choice_odds(session, 0)   # {chance (0..1), text, ok, reason}
## [/codeblock]

const SEVERITY_ORDER := {"urgent": 0, "warn": 1, "goal": 2, "tip": 3}
const _QuestRules := preload("res://src/gameplay/quests/quest_rules.gd")
const _InsectColonyKeeper := preload("res://src/gameplay/character/insect_colony_keeper.gd")


## Every goal that applies now, most severe first.
static func goals(s: GameSession) -> Array:
	var out: Array = []
	if s.player == null or s.life_over:
		return out
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file("session_advisor")
	if s.has_pending_event():
		out.append(_g("event", "urgent", "An event is waiting: %s" % s.pending_event.title, "event", "Answer the event"))
	if s.has_pending_mercy():
		var m_tid: String = str(s.pending_mercy.get("target_id", ""))
		var m_name: String = str(s.db.get_record("people", m_tid).get("name", m_tid)) if s.db != null and m_tid != "" else "your foe"
		out.append(_g("mercy", "urgent", "Decide the fate of %s (spare or kill)." % m_name, "mercy", "Decide fate of %s" % m_name))

	var life: float = CultivationRules.lifespan(c, gd, sh).total
	var left: float = life - c.age
	var bottleneck: bool = CultivationRules.at_bottleneck(c, gd)
	if left <= float(cfg.lifespan_warning_years):
		var sev: String = "urgent" if left <= float(cfg.lifespan_urgent_years) else "warn"
		out.append(_g("lifespan", sev, "Thọ nguyên: %.1f years left (dies at %d). Only a breakthrough or a life-extending pill adds years." % [left, int(life)], "breakthrough" if bottleneck else ""))
	if c.vitality * 100.0 < float(cfg.khi_huyet_warning_pct):
		out.append(_g("khi_huyet", "warn", "Khí huyết %d%%: you are wounded and weaker in fights. Rest (cultivate) before exploring." % int(c.vitality * 100.0), "cul %d" % int(cfg.menu.cultivate_seasons), "Rest and cultivate a year"))
	if c.dan_doc >= float(cfg.dan_doc_warning):
		out.append(_g("dan_doc", "warn", "Đan độc %.0f: pills work %d%% worse until it fades." % [c.dan_doc, int(c.dan_doc)], ""))
	if c.tam_ma >= float(cfg.tam_ma_warning):
		out.append(_g("tam_ma", "warn", "Tâm ma %.0f: a breakthrough now risks tẩu hỏa nhập ma (%.0f%%)." % [c.tam_ma, CultivationRules.backlash_chance(c, gd, sh).total], ""))

	out.append_array(_breakthrough_goals(s, c, gd, sh, bottleneck))
	out.append_array(_ladder_warnings(s, c, gd, sh))

	out.append_array(_companion_goals(s, c, cfg))
	out.append_array(_sect_goals(s, c))
	out.append_array(_quest_goals(s, c))
	if c.tree_points > 0:
		out.append(_g("tree", "goal", "%d Đạo Đồ point(s) to spend." % c.tree_points, "tree", "Spend %d Đạo Đồ point(s)" % c.tree_points))
	out.append_array(_field_goals(s, c, gd, sh))
	out.append_array(_craft_goals(s, c, gd, sh))
	out.append_array(_gear_goals(s, c, gd, sh))
	for it in s.db.items_of(c.id):
		if it.kind == "treasure":
			out.append(_g("treasure_" + str(it.id), "goal", "You hold %s. Using it changes your linh căn for good." % it.name, "use %s" % it.id, "Use %s" % it.name))
	out.append_array(_investment_goals(s, c, gd, sh))
	if c.linh_thach < int(cfg.low_linh_thach):
		if can_work_here(s):
			out.append(_g("money", "tip", "Only %d linh thạch. Missions and bounties pay." % c.linh_thach, "mission", "Earn linh thạch (mission / bounty)"))
		else:
			var work: String = nearest_work_place(s)
			var hop: String = next_hop(s, c.location_id, work)
			var wname: String = str(s.db.get_record("places", work).get("name", work))
			out.append(_g("money", "tip", "Only %d linh thạch, and no work here. %s has bounties." % [c.linh_thach, wname] if work != "" else "Only %d linh thạch; no bounties anywhere near." % c.linh_thach,
				("go %s" % hop) if hop != "" else "", "Travel toward %s for bounty work" % wname))

	var indexed: Array = []
	for i in out.size():
		indexed.append([out[i], i])
	indexed.sort_custom(func(a, b):
		var sa: int = SEVERITY_ORDER[a[0].severity]
		var sb: int = SEVERITY_ORDER[b[0].severity]
		return sa < sb or (sa == sb and a[1] < b[1]))
	return indexed.map(func(x): return x[0])


## Pure-peek v2 seasonal companion upkeep summary computed from `creatures_linh_thu.json` and
## `creatures_linh_trung.json` (Spirit Beasts Rule 2; replaces retired v1 `feed_cost` / `feed_lt_by_realm`).
## Returns safe zero defaults on empty rosters or null session/player.
static func companion_seasonal_upkeep(s: GameSession) -> Dictionary:
	var out := {
		"beast_feed_lt": 0,
		"colony_feed_lt": 0,
		"total_feed_lt": 0,
		"colony_diet_value": 0,
	}
	if s == null or s.player == null or s.gd == null or s.db == null:
		return out
	var c: Character = s.player
	var bk: BeastKeeper = s.beasts if s.beasts != null else BeastKeeper.new(s.gd, s.db)
	var ck: _InsectColonyKeeper = s.colonies if s.colonies != null else _InsectColonyKeeper.new(s.gd, s.db)
	var b_total: int = 0
	for raw_b in bk.owned(c):
		var b: Dictionary = raw_b as Dictionary
		if not bool(b.get("hatched_this_season", false)):
			b_total += bk.beast_feed_season(c, b)
	var c_total: int = 0
	var c_diet: int = 0
	for raw_col in c.insect_colonies:
		if not (raw_col is Dictionary):
			continue
		var col: Dictionary = raw_col as Dictionary
		var mode: String = str(col.get("mode", "maintain"))
		if mode == "dormant" or bool(col.get("hatched_this_season", false)) or bool(col.get("evolved_this_season", false)):
			continue
		var prepaid: int = maxi(0, int(col.get("prepaid_feed_lt", 0)))
		if mode == "maintain":
			c_total += maxi(0, ck.maintain_feed(c, col) - prepaid)
		else:
			var plan: Dictionary = ck.plan_auto_feed(c, col)
			c_total += int(plan.get("stone_due", 0))
			c_diet += int(plan.get("v_diet_season", 0))
	out["beast_feed_lt"] = b_total
	out["colony_feed_lt"] = c_total
	out["total_feed_lt"] = b_total + c_total
	out["colony_diet_value"] = c_diet
	return out


## v2 companion goals: low-loyalty Spirit Beasts (seasonal v2 bill) and colonies at risk of unpaid shortfall.
static func _companion_goals(s: GameSession, c: Character, cfg: Dictionary) -> Array:
	var out: Array = []
	if s.beasts != null:
		var loy_warn: int = int(cfg.get("beast_loyalty_warning", 40))
		for raw_b in s.beasts.owned(c):
			var b: Dictionary = raw_b as Dictionary
			if int(b.get("loyalty", 0)) < loy_warn:
				var bill: int = s.beasts.beast_feed_season(c, b)
				var bname: String = str(b.get("nickname", ""))
				if bname == "":
					bname = str(b.get("name", b.get("id", "Linh thú")))
				out.append(_g(
					"beast_" + str(b.get("id", "")),
					"warn",
					"%s is hungry and may leave (loyalty %d); feeding costs %d LT a season." % [bname, int(b.get("loyalty", 0)), bill],
					"beasts",
					"Check your linh thú"
				))
	if s.colonies != null and not c.insect_colonies.is_empty():
		for raw_col in c.insect_colonies:
			if not (raw_col is Dictionary):
				continue
			var col: Dictionary = raw_col as Dictionary
			var mode: String = str(col.get("mode", "maintain"))
			if mode == "dormant" or bool(col.get("hatched_this_season", false)) or bool(col.get("evolved_this_season", false)):
				continue
			var cid: String = str(col.get("id", ""))
			var sid: String = str(col.get("species_id", cid))
			var sdef: Dictionary = s.colonies.species_def(sid)
			var cname: String = str(sdef.get("name_vi", sdef.get("name", sid)))
			var prepaid: int = maxi(0, int(col.get("prepaid_feed_lt", 0)))
			if mode == "maintain":
				var due: int = maxi(0, s.colonies.maintain_feed(c, col) - prepaid)
				if c.linh_thach < due:
					out.append(_g(
						"colony_" + cid,
						"warn",
						"%s needs %d LT this season to maintain or risks Hunger Shock." % [cname, due],
						"beasts",
						"Check your companions"
					))
			else:
				var plan: Dictionary = s.colonies.plan_auto_feed(c, col)
				if not bool(plan.get("can_pay", false)):
					out.append(_g(
						"colony_" + cid,
						"warn",
						"%s lacks seasonal diet/stones (%d LT, %d diet value) and risks Hunger Shock." % [cname, int(plan.get("stone_due", 0)), int(plan.get("v_diet_season", 0))],
						"beasts",
						"Check your companions"
					))
	return out


## Sects & Missions (rules 20, F13): a sect seated here that would take a loose cultivator, and a promotion whose gate
## is met.
static func _sect_goals(s: GameSession, c: Character) -> Array:
	var out: Array = []
	if s.sect_members == null:
		return out
	if c.sect_id == "":
		var here: Dictionary = s.db.get_record("sects", str(s.db.get_record("places", c.location_id).get("sect_id", "")))
		if not here.is_empty() and bool(s.sect_members.can_join(c, here).ok):
			out.append(_g("sect_join", "tip", "%s has its seat here and would take you as an %s." % [here.name,
				s.sect_members.rank_name(str(s.gd.session().sect.join_rank))], "join", "Join %s" % here.name))
	else:
		var need: Dictionary = s.sect_members.promotion_needs(c)
		if (need.missing as Array).is_empty():
			out.append(_g("sect_promote", "goal", "You may be promoted to %s (%d contribution)." % [
				s.sect_members.rank_name(str(need.rank)), int(need.gate.contribution)], "promote", "Seek promotion"))
	return out


## Active Template Quests (#31): current stage objective/destination, with tight-deadline warning when
## remaining required stage seasons exceed remaining deadline seasons.
static func _quest_goals(s: GameSession, c: Character) -> Array:
	var out: Array = []
	if s.quests == null or s.db == null:
		return out
	var now_s: int = s.season_index()
	for q in s.quests.active_quests(c.id):
		var qid: String = str(q.get("id", ""))
		var qname: String = str(q.get("name", qid))
		var plan_q: Dictionary = Dictionary(q.get("plan", q))
		var stages: Array = Array(plan_q.get("stages", q.get("stages", [])))
		var st_idx: int = clampi(int(q.get("stage", 1)) - 1, 0, maxi(0, stages.size() - 1))
		if stages.is_empty():
			continue
		var cur_st: Dictionary = Dictionary(stages[st_idx])
		var kind: String = str(cur_st.get("kind", ""))
		var seasons_left: int = maxi(0, int(q.get("deadline_season", now_s)) - now_s)
		var rem_s: int = 0
		for i in range(st_idx, stages.size()):
			var si: int = _QuestRules.stage_seasons(s.gd, Dictionary(stages[i]))
			if i == st_idx and str(Dictionary(stages[i]).get("kind", "")) == "mission":
				si = maxi(0, si - int(Dictionary(stages[i]).get("seasons_done", 0)))
			rem_s += si
		var tight: bool = rem_s > seasons_left
		var sev: String = "warn" if tight else "goal"
		var place_id: String = str(cur_st.get("place_id", ""))
		var place_name: String = str(s.db.get_record("places", place_id).get("name", "")) if place_id != "" else ""
		var desc: String = str(cur_st.get("description", kind))
		var text: String = "Quest '%s' (stage %d/%d, %s): %s%s (%d season(s) left)." % [
			qname,
			int(q.get("stage", 1)),
			stages.size(),
			kind,
			desc,
			(" at %s" % place_name) if place_name != "" else "",
			seasons_left,
		]
		if tight:
			text = "Tight deadline! " + text
		var cmd: String = ""
		var action_lbl: String = ""
		if place_id != "" and place_id != c.location_id:
			var hop: String = next_hop(s, c.location_id, place_id)
			if hop != "":
				cmd = "go %s" % hop
				action_lbl = "Travel toward %s for '%s'" % [place_name, qname]
		out.append(_g("quest_" + qid, sev, text, cmd, action_lbl))
	return out


## Warnings from the ladder and techniques: a full bar wasting tu vi, a main method past its
## tier, a next-tier method to buy, and the brews still possible.
static func _ladder_warnings(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	var main: Dictionary = CongPhap.main_entry(c)
	if main.is_empty():
		out.append(_g("technique", "warn", "No main method in the slot: you cultivate crudely. Use 'tech' and 'slot main <row>'.", "tech", "Check your techniques"))
	else:
		var max_realm: int = gd.realm_index(str(CongPhap.tier_of(gd, main.def).max_realm))
		if c.realm_index > max_realm:
			out.append(_g("technique", "warn", "%s stops at %s: speed x0.25 until you change method." % [main.def.name, gd.realm(max_realm).name], "tech", "Check your techniques"))
		elif c.realm_index == max_realm and CultivationRules.at_great_perfection(c, gd):
			out.append(_g("technique", "tip", "%s reaches no further than this realm; find the next tier before you break through." % main.def.name, ""))
	if CultivationRules.at_great_perfection(c, gd):
		var plan: Dictionary = brew_plan(s)
		var p_none: float = pow(1.0 - float(plan.p_brew), float(plan.b))
		out.append(_g("brews", "tip", "%d brew(s) possible this realm; chance of brewing no pill %.0f%%." % [int(plan.b), p_none * 100.0], ""))
	return out


## Cultivation progress: {rate, seasons_to_stage, bottleneck, requirement}. seasons_to_stage
## is -1 at a bình cảnh or when the rate is zero.
static func progress(s: GameSession) -> Dictionary:
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var density: float = float(s.db.get_record("places", c.location_id).get("density", 1.0))
	var rate: float = CultivationRules.rate_per_season(c, s.gd, s.db, sh, density, false, s.db.get_record("places", c.location_id).get("qi", {})).total
	var req: float = CultivationRules.level_requirement(c, s.gd)
	var bottleneck: bool = CultivationRules.at_bottleneck(c, s.gd)
	var seasons: int = -1
	if not bottleneck and rate > 0.0:
		seasons = int(ceil(maxf(req - c.tu_vi, 0.0) / rate))
	return {"rate": rate, "seasons_to_stage": seasons, "bottleneck": bottleneck, "requirement": req}


## Breakthrough odds now (best pill held, talismans in the bag previewed, not used):
## {chance, pill, used, breakdown}.
static func breakthrough_odds(s: GameSession) -> Dictionary:
	var c: Character = s.player
	if c.realm_index >= s.gd.realms().size() - 1:
		return {"chance": 0.0, "pill": {}, "used": [], "breakdown": null}
	var tag: String = str(s.gd.realm(c.realm_index + 1).entry_requirement.item_tag)
	var pill: Dictionary = best_pill(s, tag)
	var sh: StatSheet = s.sheet()
	var cond: Dictionary = CultivationRules.breakthrough_condition(c, s.gd, s.local_density(sh))
	var rank: int = int(pill.quality) if not pill.is_empty() and cond.met else -1
	var talisman: bool = rank >= 0 and s.talisman_available()
	var b: Breakdown = CultivationRules.breakthrough_chance(c, s.gd, sh, rank, talisman)
	return {"chance": b.total, "pill": pill, "used": ["Phá Cảnh Phù"] if talisman else [], "breakdown": b, "condition": cond}


## Formulas D: the brews that count from now, by the counting rule: {b, years_first, p_brew}. The
## first attempt waits for the full bar and each later one for the refill plus the attempt's
## season; a brew counts if its attempt starts at least one season before the cap. Plots count as
## empty (B_remaining from the plot state is not built). Packing is greedy over the plots.
static func brew_plan(s: GameSession) -> Dictionary:
	var c: Character = s.player
	var gd: GameData = s.gd
	if c.realm_index >= gd.realms().size() - 1:
		return {"b": 0, "years_first": 0.0, "p_brew": 0.0}
	var sh: StatSheet = s.sheet()
	var recipe: Dictionary = recipe_for_tag(gd, str(gd.realm(c.realm_index + 1).entry_requirement.item_tag))
	var h: float = CharacterRules.herb_growth(c, gd, sh).total
	var plots: int = s.field.plot_count(c, sh)
	var p_brew: float = s.alchemy.success_chance(c, sh, recipe).total / 100.0
	if recipe.is_empty() or h <= 0.0:
		return {"b": 0, "years_first": INF, "p_brew": p_brew}
	var cap: float = CultivationRules.lifespan(c, gd, sh).total
	var season: float = 1.0 / float(gd.cultivation_rules().seasons_per_year)
	var rate: float = maxf(float(progress(s).rate), 1.0)
	var climb: float = _seasons_to_full_bar(c, gd, rate) * season
	var refill: float = float(gd.breakthrough_rules().failure_tu_vi_loss_pct) * Ladder.bar_cost(gd, c.realm_index) / _rate_at_stage(c, gd, rate, Ladder.GREAT_PERFECTION) * season
	var first: float = _pack_capacity(recipe, 1, plots, gd) / h
	var b: int = 0
	var last: float = c.age + maxf(first, climb)
	while last <= cap - season:
		b += 1
		last = maxf(c.age + _pack_capacity(recipe, b + 1, plots, gd) / h, last + refill + season)
	return {"b": b, "years_first": first, "p_brew": p_brew}


## [param rate], the rate now, moved to another stage of the realm by the root curve.
static func _rate_at_stage(c: Character, gd: GameData, rate: float, stage: int) -> float:
	var groups: Array = gd.realm(c.realm_index).stage_curve_groups
	var row: Dictionary = gd.attributes().element_count_curve.get(str(c.linh_can.n_eff(gd)), {})
	return rate * float(row.get(groups[clampi(stage, 0, groups.size() - 1)], 1.0)) / maxf(CultivationRules.curve_factor(c, gd), 0.01)


## Seasons until the bottleneck bar is full, stage by stage from the rate now.
static func _seasons_to_full_bar(c: Character, gd: GameData, rate: float) -> float:
	var held: float = c.tu_vi
	var seasons: float = 0.0
	for level in range(c.level, Ladder.band(gd, c.realm_index)[1]):
		seasons += maxf(Ladder.level_cost(gd, level) - held, 0.0) / _rate_at_stage(c, gd, rate, Ladder.stage_of_level(gd, level))
		held = 0.0
	return seasons + maxf(Ladder.bar_cost(gd, c.realm_index) - held, 0.0) / _rate_at_stage(c, gd, rate, Ladder.GREAT_PERFECTION)


## Whether [param herb_id] is a main herb of [param recipe] (Alchemy rule 11).
static func _is_main_herb_of(recipe: Dictionary, herb_id: String) -> bool:
	for ing in recipe.get("ingredients", []):
		if Alchemy.is_herb_entry(ing) and str(ing.herb) == herb_id:
			return true
	return false


## The plant plan (Formulas D): the herb the next free plot should grow. Recipes are filled in
## order, counting herbs held and growing, so plots rotate into the staggered layout. Returns a
## herb id, or "" when [param recipes] brews are covered.
static func next_plant(s: GameSession, recipe: Dictionary, recipes: int) -> String:
	var c: Character = s.player
	var supply: Dictionary = {}
	var by_element: Dictionary = {}   # element -> value of its herbs held or growing, not yet given to a recipe
	for it in s.db.items_of(c.id):
		if it.kind == "herb":
			supply[it.template] = int(supply.get(it.template, 0)) + 1
	for k in recipes:
		for ing in recipe.ingredients:
			if not Alchemy.is_herb_entry(ing):
				# Alchemy rule 5: an element value is covered by value, not by herb count: a held herb counts at its value
				# now (it no longer ages), a planted one at its value when ripe. Short, the plan grows the element's basic
				# herb. Main herbs are counted first, so they are not taken here.
				var el: String = str(ing.element)
				if not by_element.has(el):
					by_element[el] = _element_value_owned(s, recipe, el)
				if float(by_element[el]) >= float(ing.value) - 1e-9:
					by_element[el] = float(by_element[el]) - float(ing.value)
					continue
				return Alchemy.basic_herb(s.gd, el)
			for i in int(ing.qty):
				var left: int = int(supply.get(ing.herb, 0))
				if left > 0:
					supply[ing.herb] = left - 1
				else:
					return str(ing.herb)
	return ""


## The value of [param element] in the player's herbs that are not a main herb of [param recipe]: held herbs at their
## value now, planted herbs at their value when ripe (at least mature_years), by Item Database Formula B.
static func _element_value_owned(s: GameSession, recipe: Dictionary, element: String) -> float:
	var total: float = 0.0
	for it in s.db.items_of(s.player.id):
		if it.kind != "herb" or _is_main_herb_of(recipe, str(it.template)):
			continue
		var t: Dictionary = s.gd.herb(str(it.template))
		if not ItemFactory.herb_elements(t).has(element):
			continue
		var age: float = float(it.age)
		if int(it.get("plot", -1)) >= 0:
			age = maxf(age, float(t.get("mature_years", 1.0)))
		total += Alchemy.value_at(s.gd, str(it.template), age)
	return total


## C_k: the smallest herb-years per plot that fit [param k] recipes' herbs in [param plots] plots.
static func _pack_capacity(recipe: Dictionary, k: int, plots: int, gd: GameData = null) -> float:
	var ages: Array = []
	for ing in recipe.ingredients:
		if not Alchemy.is_herb_entry(ing):
			# an element value: the basic herb's cheaper plan (cycling mature herbs or one old herb), Alchemy rule 5
			if gd != null:
				for i in k:
					ages.append_array(Alchemy.companion_ages(gd, str(ing.element), float(ing.value)))
			continue
		for i in int(ing.qty) * k:
			ages.append(float(ing.min_age))
	ages.sort()
	ages.reverse()
	var loads: Array = []
	loads.resize(maxi(plots, 1))
	loads.fill(0.0)
	for a in ages:
		var best: int = 0
		for i in loads.size():
			if float(loads[i]) < float(loads[best]):
				best = i
		loads[best] = float(loads[best]) + float(a)
	return float(loads.max())


## Odds of one choice of the pending event: {chance (0..1, or -1 without a check), text, ok, reason}.
static func choice_odds(s: GameSession, index: int) -> Dictionary:
	var ev: Dictionary = s.pending_event
	var ch: Dictionary = ev.choices[index]
	var sh: StatSheet = s.sheet()
	var used: Array = Talismans.apply_for_check(s.player, s.gd, s.db, sh, str(ch.check.type), bool(ch.check.get("evade", false)), false)
	if used.is_empty():
		used = []
	var allowed: Dictionary = s.resolver.can_choose(s.player, ev, index)
	var out := {"chance": -1.0, "text": "no check", "ok": allowed.ok, "reason": allowed.reason}
	match str(ch.check.type):
		"stat":
			var evade: bool = bool(ch.check.get("evade", false))
			var p: float = s.resolver.stat_check_chance(s.player, sh, ch.check.stat, float(ch.check.difficulty), evade).total
			out.chance = p
			out.text = "%s %d vs %d" % [_stat_name(s.gd, str(ch.check.stat)), int(sh.effective(str(ch.check.stat), s.player)), int(ch.check.difficulty)]
			if evade and sh.total("stealth") > 0.0:
				out.text += " + stealth %d" % int(sh.total("stealth"))
		"combat":
			var enemy := Character.from_dict(s.db.get_record("people", ch.check.enemy))
			var fo: Dictionary = s.resolver.fight_odds(s.player, sh, enemy)
			if fo.ran:   # the fight engine is on: its own odds (ADR-0001 step 4)
				out.chance = float(fo.chance)
				out.text = "fight: won %d of %d trial fights" % [roundi(float(fo.chance) * float(fo.samples)), int(fo.samples)]
			else:
				var mine: float = CombatPower.compute(s.player, s.gd, s.db, sh).total
				var theirs: float = s.builds.power_of(enemy)
				var cfg: Dictionary = s.gd.combat().duel
				var k: float = float(cfg.ratio_exponent)
				var p2: float = pow(maxf(mine, 1.0), k) / (pow(maxf(mine, 1.0), k) + pow(maxf(theirs, 1.0), k))
				p2 += (sh.effective("khi_van", s.player) - float(enemy.base_stat("khi_van"))) * float(cfg.khi_van_per_point)
				out.chance = clampf(p2, float(cfg.min_win_chance), float(cfg.max_win_chance))
				out.text = "fight: chiến lực %.0f vs %.0f" % [mine, theirs]
	if not used.is_empty():
		out.text += " + " + ", ".join(used)
	return out


## Context menu: goal commands first, then what can be done at this place.
static func actions(s: GameSession) -> Array:
	var out: Array = []
	if s.player == null or s.life_over:
		return [{"label": "Begin a new life", "command": "new", "group": "life"}]
	if s.has_pending_event():
		for i in s.pending_event.choices.size():
			out.append({"label": str(s.pending_event.choices[i].label), "command": "choose %d" % (i + 1), "group": "event"})
		return out
	var c: Character = s.player
	var cfg: Dictionary = s.gd.file("session_advisor").menu
	var seen: Dictionary = {}
	for g in goals(s):
		if g.command == "" or seen.has(g.command) or seen.size() >= int(cfg.max_goal_entries):
			continue
		seen[g.command] = true
		out.append({"label": str(g.action) if str(g.action) != "" else _short(g.text, int(cfg.label_max_chars)), "command": g.command, "group": "goal"})
	var place: Dictionary = s.db.get_record("places", c.location_id)
	var std: Array = [
		{"label": "Cultivate 1 year", "command": "cul %d" % int(cfg.cultivate_seasons), "group": "time"},
		{"label": "Closed-door %d years" % int(cfg.closed_door_years), "command": "bequan %d" % int(cfg.closed_door_years), "group": "time"},
		{"label": "Explore %s" % place.name, "command": "explore", "group": "time"},
	]
	if can_work_here(s):
		std.append({"label": "Mission / bounty", "command": "mission", "group": "time"})
	std.append({"label": "Travel…", "command": "go", "group": "time"})
	if c.location_id == c.home_id:
		std.append({"label": "Herb field", "command": "field", "group": "home"})
	std.append({"label": "Alchemy…", "command": "craft", "group": "home"})
	std.append({"label": "Refine a pháp bảo…", "command": "refine", "group": "home"})
	std.append({"label": "Draw talismans…", "command": "talisman", "group": "home"})
	if c.location_id == c.home_id:
		std.append({"label": "Formations (trận pháp)", "command": "formation", "group": "home"})
	if bool(place.get("market", false)):
		std.append({"label": "Market", "command": "market", "group": "place"})
	var people: Array = s.db.find("people", func(p): return p.alive and not p.get("is_player", false) and not p.get("is_beast", false) and str(p.location_id) == c.location_id)
	if not people.is_empty():
		std.append({"label": "Talk to someone… (%d here)" % people.size(), "command": "talk", "group": "place"})
	if not c.beasts.is_empty() or not c.insect_colonies.is_empty():
		var comp_total: int = c.beasts.size() + c.insect_colonies.size()
		std.append({"label": "Linh thú & Linh trùng (%d)" % comp_total, "command": "beasts", "group": "self"})
	std.append({"label": "Đạo Đồ", "command": "tree", "group": "self"})
	std.append({"label": "Character sheet", "command": "sheet", "group": "self"})
	std.append({"label": "Inventory", "command": "inv", "group": "self"})
	for a in std:
		if not seen.has(a.command):
			out.append(a)
	return out


## Nearest place (by roads) where 'mission' finds work, or "" if none is reachable.
static func nearest_work_place(s: GameSession) -> String:
	var c: Character = s.player
	var sect: Dictionary = s.db.get_record("sects", c.sect_id)
	var seen: Dictionary = {c.location_id: true}
	var queue: Array = [c.location_id]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		var pl: Dictionary = s.db.get_record("places", cur)
		if cur != c.location_id and (bool(pl.get("bounties", false)) or (not sect.is_empty() and sect.hq_place_id == cur)):
			return cur
		for l in pl.get("links", []):
			if not seen.has(l.to):
				seen[l.to] = true
				queue.append(l.to)
	return ""


## The first road to take from [param from] toward [param to] ("" if unreachable or there).
static func next_hop(s: GameSession, from: String, to: String) -> String:
	if from == to or to == "":
		return ""
	var prev: Dictionary = {from: ""}
	var queue: Array = [from]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if cur == to:
			break
		for l in s.db.get_record("places", cur).get("links", []):
			if not prev.has(l.to):
				prev[l.to] = cur
				queue.append(l.to)
	if not prev.has(to):
		return ""
	var step: String = to
	while prev[step] != from:
		step = prev[step]
	return step


## True when 'mission' would find work at the player's location.
static func can_work_here(s: GameSession) -> bool:
	var c: Character = s.player
	var place: Dictionary = s.db.get_record("places", c.location_id)
	var sect: Dictionary = s.db.get_record("sects", c.sect_id)
	return bool(place.get("bounties", false)) or (not sect.is_empty() and sect.hq_place_id == c.location_id)


# --- Goal builders ---------------------------------------------------------------------

static func _breakthrough_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet, bottleneck: bool) -> Array:
	if c.realm_index >= gd.realms().size() - 1:
		return []
	var next: Dictionary = gd.realm(c.realm_index + 1)
	var tag: String = str(next.entry_requirement.item_tag)
	var pill: Dictionary = best_pill(s, tag)
	var prefix: String = "Bình cảnh! " if bottleneck else "Toward %s: " % next.name
	var sev: String = "urgent" if bottleneck else "goal"
	if not pill.is_empty():
		var chance: float = breakthrough_odds(s).chance * 100.0
		if bottleneck:
			return [_g("breakthrough", "urgent", "Bình cảnh reached and you hold %s: break through (%.0f%%)." % [pill.name, chance], "breakthrough", "Break through to %s (%.0f%%)" % [next.name, chance])]
		var prog: Dictionary = progress(s)
		return [_g("breakthrough", "tip", "%s ready for %s (%.0f%% now). Reach the bình cảnh first%s." % [pill.name, next.name, chance, _eta(gd, c, prog)], "")]
	var recipe: Dictionary = recipe_for_tag(gd, tag)
	if recipe.is_empty():
		return [_g("breakthrough", sev, "%sfind a %s (no known recipe)." % [prefix, tag], "")]
	var parts: Array = []
	var command: String = ""
	var action: String = ""
	var plan: Dictionary = s.alchemy.find_ingredients(c, recipe)
	var level: int = c.skill_level(Alchemy.SKILL)
	if level + 1 < int(recipe.min_level):
		parts.append("Đan Đạo %d/%d (craft lesser pills to train)" % [level, int(recipe.min_level)])
	if plan.ok:
		if level + 1 >= int(recipe.min_level):
			parts.append("craft it now (%.0f%%)" % s.alchemy.success_chance(c, sh, recipe).total)
			command = "craft %s" % recipe.id
			action = "Craft %s (%.0f%%)" % [recipe.name, s.alchemy.success_chance(c, sh, recipe).total]
	else:
		for ing in recipe.ingredients:
			var st: Dictionary = ingredient_status(s, c, sh, ing)
			parts.append(st.text)
			if command == "" and st.command != "":
				command = st.command
				action = "%s — for %s" % [st.action, recipe.name]
	var market_line: String = _market_offer(s, tag)
	if market_line != "":
		parts.append(market_line)
	var base_chance: float = breakthrough_odds(s).chance * 100.0
	var text: String = "%s%s needs: %s." % [prefix, recipe.name, "; ".join(parts)]
	if bottleneck:
		text += " (Without it: %.0f%%.)" % base_chance
		if command == "":
			command = "breakthrough"
			action = "Attempt the breakthrough without a pill (%.0f%%)" % base_chance
	return [_g("breakthrough", sev, text, command, action)]


## Where one recipe ingredient stands: {text, command, action, ready}. A recipe may need several
## of a herb, so held, ripening and missing herbs are counted against [code]ing.qty[/code].
static func ingredient_status(s: GameSession, c: Character, sh: StatSheet, ing: Dictionary) -> Dictionary:
	var gd: GameData = s.gd
	if not Alchemy.is_herb_entry(ing):
		return _element_status(s, c, sh, ing)
	var herb: Dictionary = gd.herb(str(ing.herb))
	var need_age: float = float(ing.min_age)
	var qty: int = int(ing.qty)
	var label: String = "%s ≥%.0fy%s" % [herb.get("name", ing.herb), need_age, " x%d" % qty if qty > 1 else ""]
	# Alchemy rule 5: a main herb needs qty herbs of that herb, each at least min_age (no substitution)
	var need_e: float = float(qty)
	var have_e: float = 0.0
	for i in s.db.items_of(c.id):
		if i.kind == "herb" and int(i.get("plot", -1)) < 0 and i.template == ing.herb and float(i.age) >= need_age - 1e-9:
			have_e += 1.0
	if have_e >= need_e - 1e-9:
		return {"text": "%s ✓" % label, "command": "", "action": "", "ready": true}
	var have: int = 0
	var growing: Array = []
	var planted: Dictionary = s.field.planted(c)
	for p in planted.keys():
		var h: Dictionary = planted[p]
		if h.template != ing.herb:
			continue
		if float(h.age) >= need_age:
			return {"text": "%s ripe in plot %d" % [label, int(p)], "command": "harvest %d" % int(p), "action": "Harvest %s (plot %d)" % [herb.get("name", ing.herb), int(p)], "ready": true}
		growing.append(h)
	if have + growing.size() >= qty:
		var years: float = 0.0
		for h in growing:
			years = maxf(years, s.field.years_until(c, sh, h, need_age))
		return {"text": "%s growing (%.1f y left)" % [label, years], "command": "", "action": "", "ready": false}
	# A young herb in the bag only ages once it is planted.
	var young: Array = s.db.items_of(c.id).filter(func(i): return i.kind == "herb" and int(i.get("plot", -1)) < 0 and i.template == ing.herb and float(i.age) < need_age)
	young.sort_custom(func(a, b): return float(a.age) > float(b.age))
	if not young.is_empty():
		var y: Dictionary = young[0]
		var at_home: bool = c.location_id == c.home_id
		var free: bool = s.field.free_plot(c, sh) != -1
		var where: String = "plant it to keep it aging" if at_home and free else ("free a plot and plant it" if at_home else "plant it at home")
		return {"text": "%s: you hold one aged %.0fy; %s" % [label, float(y.age), where], "command": "plant %s" % y.id if at_home and free else "",
			"action": "Plant your %s (%.0fy)" % [herb.get("name", ing.herb), float(y.age)], "ready": false}
	var home_fit: Dictionary = HerbFit.fit(gd, herb, s.db.get_record("places", c.home_id))
	var at: Dictionary = s.db.get_record("places", c.location_id)
	var sold_here: bool = bool(at.get("market", false)) and s.market.stock(str(at.id)).any(func(i): return i.kind == "herb" and i.template == ing.herb)
	if not sold_here and (not bool(home_fit.plantable) or int(herb.get("rarity", 99)) > int(gd.session().field.seed_rarity_by_realm[c.realm_index])):
		var ground: Dictionary = herb_ground_for(s, str(ing.herb))
		if not ground.is_empty():
			var here: bool = c.location_id == str(ground.id)
			return {"text": "%s: %s; gather it at %s (a wild herb ground)" % [label, "it cannot grow at home" if not bool(home_fit.plantable) else "no seeds sold", ground.name],
				"command": "explore" if here else "go %s" % ground.id, "action": "Gather %s at %s" % [herb.get("name", ing.herb), ground.name],
				"ready": false, "gather_at": str(ground.id), "price": market_price_estimate(s, str(ing.herb))}
	if int(herb.get("rarity", 99)) <= int(gd.session().field.seed_rarity_by_realm[c.realm_index]) and bool(home_fit.plantable):
		return {"text": "%s: plant a seed (%d LT)" % [label, int(herb.seed_price)], "command": "plant %s" % ing.herb if c.location_id == c.home_id else "", "action": "Plant %s (%d LT)" % [herb.get("name", ing.herb), int(herb.seed_price)], "ready": false}
	# Seeds are not sold or cannot grow at home: buy mature herbs here, which count one equivalent each (Item Database
	# Formula B), or one to plant and age
	var place: Dictionary = s.db.get_record("places", c.location_id)
	if bool(place.get("market", false)):
		var offers: Array = s.market.stock(place.id).filter(func(i): return i.kind == "herb" and i.template == ing.herb)
		offers.sort_custom(func(a, b): return float(a.age) > float(b.age))
		if not offers.is_empty():
			var o: Dictionary = offers[0]
			var price: int = s.market.buy_price(c, sh, o)
			var short: int = int(ceil(need_e - have_e - 1e-9))
			return {"text": "%s: %d of %d held; this market sells mature ones at %d LT (%d more)" % [label, int(have_e), int(need_e), price, short],
				"command": "buy %s" % o.id if c.linh_thach >= price else "", "action": "Buy %s (%d LT)" % [herb.get("name", ing.herb), price],
				"ready": false, "price": price}
	var est: int = market_price_estimate(s, str(ing.herb))
	return {"text": "%s: no seeds sold; find one exploring" % label, "command": "", "action": "", "ready": false, "price": est}


## An element-value ingredient's status (Alchemy rule 5): met by the value held; otherwise the element's basic herb is
## planned like a main herb of mature ones, enough of them to make up the shortfall.
static func _element_status(s: GameSession, c: Character, sh: StatSheet, ing: Dictionary) -> Dictionary:
	var gd: GameData = s.gd
	var el: String = str(ing.element)
	var need: float = float(ing.value)
	var have: float = 0.0
	for i in s.db.items_of(c.id):
		if i.kind == "herb" and int(i.get("plot", -1)) < 0 and ItemFactory.herb_elements(gd.herb(str(i.template))).has(el):
			have += Alchemy.value_at(gd, str(i.template), float(i.age))
	var label: String = Alchemy.entry_label(gd, ing)
	if have >= need - 1e-9:
		return {"text": "%s ✓" % label, "command": "", "action": "", "ready": true}
	var basic: String = Alchemy.basic_herb(gd, el)
	if basic == "":
		return {"text": "%s: %.0f of %.0f held" % [label, have, need], "command": "", "action": "", "ready": false}
	var t: Dictionary = gd.herb(basic)
	var mature: float = float(t.get("mature_years", 1.0))
	var n: int = int(ceil((need - have) / maxf(float(t.get("base_value", 1)), 1e-9) - 1e-9))
	# The ripe basic herbs already held are counted in [have]: the shortfall asks for n more on top of them.
	var held_ripe: int = s.db.items_of(c.id).filter(func(i): return i.kind == "herb" and int(i.get("plot", -1)) < 0 and i.template == basic and float(i.age) >= mature - 1e-9).size()
	var st: Dictionary = ingredient_status(s, c, sh, {"herb": basic, "min_age": mature, "qty": held_ripe + maxi(n, 1)})
	st["text"] = "%s: %.0f of %.0f held; %s" % [label, have, need, str(st.text)]
	return st


## The nearest known wild herb ground of [param herb_id] (Travel & Map rule 18), by straight-line tiles; {} if none.
static func herb_ground_for(s: GameSession, herb_id: String) -> Dictionary:
	if s.knowledge == null:
		return {}
	var here: Dictionary = s.db.get_record("places", s.player.location_id)
	var best: Dictionary = {}
	var best_d: int = 1 << 30
	for pid in s.knowledge.places:
		var p: Dictionary = s.db.get_record("places", str(pid))
		if not Array(p.get("herb_grounds", [])).any(func(g): return str(g.herb) == herb_id):
			continue
		if p.has("cycle") and not bool(MapChange.realm_state(p, s.season_index(), str(s.db.get_record("world", "w_meta").get("seed", ""))).open):
			continue   # a sealed secret realm cannot be explored now
		var d: int = maxi(absi(int(p.tile[0]) - int(here.tile[0])), absi(int(p.tile[1]) - int(here.tile[1])))
		if d < best_d:
			best_d = d
			best = p
	return best


## Typical market price of a herb that seeds cannot provide: a mature one, as shops sell them (Trade Goods rule 10,
## user decision 2026-11-20; a mid-aged herb is now a treasure on Item Database Formula B's curve, so pricing one led the
## balance bot to save for ~1,300 LT it never needed).
static func market_price_estimate(s: GameSession, herb_id: String) -> int:
	var h: Dictionary = s.items.herb(herb_id, float(s.gd.herb(herb_id).get("mature_years", 1.0)))
	return s.market.buy_price(s.player, s.sheet(), h)


static func _field_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	if c.location_id != c.home_id:
		return out
	var free: int = s.field.free_plot(c, sh)
	if free != -1:
		out.append(_g("plot", "tip", "Plot %d of your linh điền is empty." % free, "plant", "Plant something (plot %d is empty)" % free))
	return out


static func _craft_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	for r in gd.recipes():
		if str(r.effect.type) == "breakthrough":
			continue
		if c.skill_level(Alchemy.SKILL) + 1 < int(r.min_level):
			continue
		if s.alchemy.find_ingredients(c, r).ok:
			out.append(_g("craft_" + str(r.id), "tip", "You can craft %s (%.0f%%)." % [r.name, s.alchemy.success_chance(c, sh, r).total], "craft %s" % r.id, "Craft %s (%.0f%%)" % [r.name, s.alchemy.success_chance(c, sh, r).total]))
	return out


static func _gear_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	for it in s.db.items_of(c.id):
		if it.kind != "artifact" or c.equipped.has(it.id):
			continue
		var slot: String = EquipSlots.slot_for(c, gd, s.db, sh, it)
		if slot == "":
			continue
		var where: String = "a free extra slot" if slot == EquipSlots.EXTRA else "your empty %s slot" % slot
		out.append(_g("equip_" + str(it.id), "tip", "%s is unused and fits %s." % [it.name, where], "equip %s" % it.id, "Equip %s" % it.name))
	return out


## Linh thạch with nothing to do: suggest a formation level or a refine the player can afford (Cave Abode: a fuller
## home suggests a higher grade first).
static func _investment_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	var at_home: bool = c.location_id == c.home_id
	var home_qi: Dictionary = s.db.get_record("places", c.home_id).get("qi", {})
	var rec: Dictionary = CaveAbode.home_rec(home_qi, c.id)
	if not rec.is_empty() and CaveAbode.used(home_qi, c) >= CaveAbode.slots(gd, CaveAbode.grade_of(rec)) and CaveAbode.grade_of(rec) < 5:
		var g: int = CaveAbode.grade_of(rec) + 1
		if CaveAbode.is_abode(rec) and g <= CaveAbode.top_grade(gd, c.realm_index):
			var cost: int = CaveAbode.grade_cost(gd, g, c.realm_index)
			if c.linh_thach >= cost * int(gd.file("session_advisor").invest_affordability_mult):
				out.append(_g("abode_raise", "tip", "Your abode's %d slots are full: grade %d gives %d for %d LT." % [CaveAbode.slots(gd, g - 1), g, CaveAbode.slots(gd, g), cost],
					"abode raise", "Raise the abode to grade %d (%d LT)" % [g, cost]))
		elif not CaveAbode.is_abode(rec) and not bool(rec.get("sect", false)):
			out.append(_g("residence_up", "tip", "Your residence's %d slots are full: a grade %d residence, or a cave abode of your own, holds more." % [CaveAbode.slots(gd, g - 1), g],
				"residence buy %d" % g, "Buy a grade %d residence here" % g))
	for f in s.formations.config().formations:
		var ck: Dictionary = s.formations.can_build(c, f.id)
		if ck.ok and c.linh_thach >= int(ck.cost.lt) * int(gd.file("session_advisor").invest_affordability_mult):
			var lv: int = s.formations.level(c, f.id) + 1
			out.append(_g("formation_" + str(f.id), "tip", "%s level %d: %s for %d LT." % [f.name, lv, gd.format_mod(str(f.stat), float(f.per_level) * float(lv)), int(ck.cost.lt)],
				"formation build %s" % f.id, "Raise %s to level %d (%d LT)" % [f.name, lv, int(ck.cost.lt)]))
			break
	var tier: int = c.realm_index
	for b in gd.artifacts_file().bases:
		var rk: Dictionary = s.refinery.check(c, b.id, tier)
		if rk.ok and c.linh_thach >= int(rk.fuel) * int(gd.file("session_advisor").invest_affordability_mult):
			out.append(_g("refine", "tip", "You can refine a %s (%.0f%%, fuel from %d LT)." % [gd.artifact_tier(tier).name, s.refinery.success_chance(c, sh, tier).total, int(rk.fuel)],
				"refine", "Refine a %s…" % gd.artifact_tier(tier).name))
			break
	if not at_home:
		return out.filter(func(g): return g.id == "refine")
	return out


static func _market_offer(s: GameSession, tag: String) -> String:
	var place: Dictionary = s.db.get_record("places", s.player.location_id)
	if not bool(place.get("market", false)):
		return ""
	for it in s.market.stock(place.id):
		if it.kind == "pill" and str(s.gd.recipe(str(it.template)).effect.get("tag", "")) == tag:
			return "or buy one here (%d LT)" % s.market.buy_price(s.player, s.sheet(), it)
	return ""


# --- Helpers ---------------------------------------------------------------------------

## The best-quality pill the player owns with this breakthrough tag, or {}.
static func best_pill(s: GameSession, tag: String) -> Dictionary:
	var pill: Dictionary = {}
	for it in s.db.items_of(s.player.id):
		if it.kind == "pill" and str(s.gd.recipe(str(it.template)).effect.get("tag", "")) == tag:
			if pill.is_empty() or int(it.quality) > int(pill.quality):
				pill = it
	return pill.duplicate(true)   # a copy, never the live record (ADR-0006 decision 3)


## The recipe whose effect carries [param tag], or {}.
static func recipe_for_tag(gd: GameData, tag: String) -> Dictionary:
	for r in gd.recipes():
		if str(r.effect.get("tag", "")) == tag:
			return r
	return {}


static func _eta(gd: GameData, c: Character, prog: Dictionary) -> String:
	var levels_left: int = Ladder.band(gd, c.realm_index)[1] - c.level
	if levels_left <= 0 or int(prog.seasons_to_stage) < 0:
		return ""
	return " (%d levels to go)" % levels_left


static func _stat_name(gd: GameData, stat: String) -> String:
	for def in gd.thien_phu_defs():
		if def.id == stat:
			return str(def.name)
	return stat


static func _short(text: String, max_chars: int) -> String:
	var cut: int = text.find(". ")
	var t: String = text if cut == -1 else text.substr(0, cut)
	return t if t.length() <= max_chars else t.substr(0, max_chars - 1) + "…"


static func _g(id: String, severity: String, text: String, command: String, action: String = "") -> Dictionary:
	return {"id": id, "severity": severity, "text": text, "command": command, "action": action}
