extends SceneTree
## Balance probe: plays whole lives through the [GameSession] API with a competent policy
## driven by [Advisor] (the same goals the player sees) and prints when each realm was
## reached. It reports observations for tuning; it is not a test and judges nothing.
##
##   Godot_console.exe --headless --path . -s res://tools/balance/autoplay.gd -- \
##       [--seeds 101,202,303] [--origins tan_tu,gia_toc,tong_mon] [--elements 0|1..5]
##       [--edge on|off] [--perk any|<id>] [--ratings off|on] [--tribulation on|off]
##       [--policy competent|bare|ceiling] [--world 300] [--max-turns 14000]
##       [--verbose] [--json | --tsv]
##
## --ratings off (default) turns Power Rankings off: its season fights feed no breakthrough odds.
## --tribulation off disables Heavenly Tribulation (#22) to isolate Gate-3 breakthrough conversion.
## --policy competent|bare|ceiling selects the macro fixture policy (canh-gioi.md AC-CG-40b/60).
## --edge off plays baseline lives (no thiên mệnh, no starting items, no cơ duyên) to tune
## the 3-in-10 baseline; --edge on (default) plays the main character with a random perk.
## --elements N plays Tự Định characters with N elements at purity 60 and all thiên phú 50,
## isolating the linh căn curve; 0 (default) rolls characters like Thiên Định.

const TREE_WEIGHTS := {
	"cultivation_speed_pct": 3.0, "cultivation_speed_per_element_pct": 3.0, "breakthrough_chance": 3.0,
	"alchemy_success": 2.0, "herb_growth_pct": 2.0, "lifespan_years": 0.5, "lifespan_pct": 2.0,
	"field_plots": 0.0, "pill_effect_pct": 1.0, "dan_doc_resist_pct": 0.5, "tam_ma_resist_pct": 0.5,
	"resist_pct": 0.005,
}
const MAX_TURNS := 14000
## Brews the plant plan keeps planted ahead.
const CFG_RECIPES := 4
const VALID_POLICIES := ["competent", "bare", "ceiling"]


func _init() -> void:
	var cfg: Dictionary = parse_args(OS.get_cmdline_user_args())
	var gd := GameData.load_from(str(cfg.data_dir))
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		quit(1)
		return
	apply_overrides(gd, cfg)
	gd.setup(gd.registry)
	gd.freeze()
	var tree := DaoDoTree.load_map(gd)
	var runner := Runner.new(gd, tree, cfg)
	var rows: Array = []
	var started: int = Time.get_ticks_msec()
	var quiet_prose: bool = bool(cfg.json) or bool(cfg.tsv)
	for seed_v in cfg.seeds:
		for origin in cfg.origins:
			var row: Dictionary = runner.run_life(int(seed_v), str(origin), int(cfg.elements))
			rows.append(row)
			if not quiet_prose:
				print(runner.row_text(row))
	var elapsed_s: float = float(Time.get_ticks_msec() - started) / 1000.0
	var summary: Dictionary = runner.build_summary(rows, cfg.origins, elapsed_s)
	if bool(cfg.json):
		print(runner.format_json(rows, summary))
	elif bool(cfg.tsv):
		print(runner.format_tsv(rows))
	else:
		print("")
		for ln in runner.format_summary_lines(rows, cfg.origins, summary):
			print(ln)
		print("(%d lives in %.0f s)" % [rows.size(), elapsed_s])
	quit(0)


## Parses CLI arguments safely without crashing on empty or missing values.
static func parse_args(args: PackedStringArray) -> Dictionary:
	var raw_seeds: Array = _list_arg(args, "--seeds", "101,202,303,404,505,606")
	var seeds: Array = []
	for x in raw_seeds:
		var sx: String = str(x).strip_edges()
		if sx.is_valid_int():
			seeds.append(int(sx))
	if seeds.is_empty():
		seeds = [101, 202, 303, 404, 505, 606]
	var origins: Array = _list_arg(args, "--origins", "tan_tu,gia_toc,tong_mon")
	if origins.is_empty():
		origins = ["tan_tu", "gia_toc", "tong_mon"]
	var raw_el: String = _scalar_arg(args, "--elements", "0")
	var elements: int = maxi(0, int(raw_el) if raw_el.is_valid_int() else 0)
	var raw_edge: String = _scalar_arg(args, "--edge", "on").to_lower()
	var raw_ratings: String = _scalar_arg(args, "--ratings", "off").to_lower()
	var raw_trib: String = _scalar_arg(args, "--tribulation", "on").to_lower()
	var raw_perk: String = _scalar_arg(args, "--perk", "any")
	var perk_id: String = "" if raw_perk == "any" else raw_perk
	var raw_policy: String = _scalar_arg(args, "--policy", "competent").to_lower()
	var policy: String = raw_policy if VALID_POLICIES.has(raw_policy) else "competent"
	var raw_world: String = _scalar_arg(args, "--world", "300")
	var world_size: int = maxi(0, int(raw_world) if raw_world.is_valid_int() else 300)
	var raw_turns: String = _scalar_arg(args, "--max-turns", str(MAX_TURNS))
	var max_turns: int = maxi(1, int(raw_turns) if raw_turns.is_valid_int() else MAX_TURNS)
	return {
		"seeds": seeds,
		"origins": origins,
		"elements": elements,
		"edge_on": raw_edge != "off" and raw_edge != "false",
		"perk_id": perk_id,
		"ratings_on": raw_ratings == "on" or raw_ratings == "true",
		"tribulation_on": raw_trib != "off" and raw_trib != "false",
		"policy": policy,
		"world_size": world_size,
		"max_turns": max_turns,
		"verbose": args.has("--verbose"),
		"json": args.has("--json"),
		"tsv": args.has("--tsv"),
		"data_dir": _scalar_arg(args, "--data-dir", GameData.DEFAULT_DIR),
	}


## Applies pre-freeze in-memory overrides to [param gd].
static func apply_overrides(gd: GameData, cfg: Dictionary) -> void:
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = bool(cfg.get("ratings_on", false))
	var world: int = maxi(0, int(cfg.get("world_size", 300)))
	gd.world_gen().people.world_cultivators = world
	gd.world_gen().people.world_cultivators_min = world


static func _scalar_arg(args: PackedStringArray, flag: String, default: String) -> String:
	var i: int = args.find(flag)
	if i != -1 and i + 1 < args.size():
		var v: String = str(args[i + 1])
		if v != "" and not v.begins_with("--"):
			return v
	return default


static func _list_arg(args: PackedStringArray, flag: String, default: String) -> Array:
	var raw: String = _scalar_arg(args, flag, default)
	var parts: Array = Array(raw.split(",", false))
	if parts.is_empty():
		return Array(default.split(",", false))
	return parts


## RefCounted runner holding all stateful and pure autoplay helpers so GdUnit4 tests can
## instantiate and verify every policy step without launching a SceneTree.
class Runner extends RefCounted:
	var gd: GameData
	var tree: DaoDoTree
	var verbose: bool = false
	var edge_on: bool = true
	var perk_id: String = ""
	var tribulation_on: bool = true
	var ratings_on: bool = false
	var policy: String = "competent"
	var world_size: int = 300
	var max_turns: int = MAX_TURNS


	func _init(p_gd: GameData, p_tree: DaoDoTree, cfg: Dictionary = {}) -> void:
		gd = p_gd
		tree = p_tree
		verbose = bool(cfg.get("verbose", false))
		edge_on = bool(cfg.get("edge_on", true))
		perk_id = str(cfg.get("perk_id", ""))
		tribulation_on = bool(cfg.get("tribulation_on", true))
		ratings_on = bool(cfg.get("ratings_on", false))
		policy = str(cfg.get("policy", "competent"))
		world_size = int(cfg.get("world_size", 300))
		max_turns = maxi(1, int(cfg.get("max_turns", MAX_TURNS)))


	## Creates an empty per-life tracking state dictionary.
	static func make_state(seed_v: int, origin: String, root_desc: String = "", n_eff: float = 0.0) -> Dictionary:
		return {
			"seed": seed_v, "origin": origin, "root": root_desc, "elements": n_eff,
			"reached": {}, "arrived": {}, "tech_price": 0, "events": 0, "mercy_events": 0,
			"bt_attempts": 0, "crafts": 0, "trips": 0, "max_lt": 0, "target": "",
			"next_trip_year": 0, "pill_sources": [], "builds": 0, "refines": 0,
			"turn": 0, "use": {}, "odds": {}, "first_lines": {}, "unreachable": {},
		}


	## Runs one full player life and calls [method GameSession.shutdown] before returning.
	func run_life(seed_v: int, origin: String, elements: int) -> Dictionary:
		var llm := LlmService.new(gd)
		llm.enabled = false
		var s := GameSession.new(gd, llm, tree)
		s.ratings_background = false
		var spec := {
			"mode": "roll", "name": "Auto", "gender": "male", "origin": origin,
			"edge": edge_on, "perk": perk_id, "tribulation_enabled": tribulation_on,
		}
		var max_el: int = gd.element_cycle().size()
		var clamped_el: int = clampi(elements, 0, max_el)
		if clamped_el > 0:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_v
			var tp: Dictionary = {}
			for def in gd.thien_phu_defs():
				tp[def.id] = 50
			var purities: Dictionary = {}
			for e in gd.element_cycle().slice(0, clamped_el):
				purities[e] = 60
			spec["character"] = CharacterFactory.custom_player(gd, rng, "Auto", "male", origin, tp, purities, []).to_dict()
		s.new_game(seed_v, spec)
		var st: Dictionary = make_state(seed_v, origin, s.player.linh_can.describe(gd), s.player.linh_can.n_eff(gd))
		for turn in max_turns:
			if s.life_over or s.player.realm_index >= gd.realms().size() - 1:
				break
			step(s, st)
			if verbose and turn % 80 == 0:
				var pl: Dictionary = plan(s)
				print("    năm %d tuổi %.0f %s LT %d Đan Đạo %d at %s | %s" % [
					s.year, s.player.age, gd.realm_label(s.player.realm_index, s.player.stage),
					s.player.linh_thach, s.player.skill_level(Alchemy.SKILL), s.player.location_id,
					"; ".join(pl.get("statuses", []).map(func(x): return x.text))
				])
			st.max_lt = maxi(int(st.max_lt), s.player.linh_thach)
		var c: Character = s.player
		st["death_age"] = c.age
		st["level"] = c.level
		st["final"] = gd.realm_label(c.realm_index, c.stage)
		var hq: Dictionary = s.db.get_record("places", c.home_id).get("qi", {})
		var hr: Dictionary = CaveAbode.home_rec(hq, c.id)
		st["home"] = "none" if hr.is_empty() else "%s%d %d/%d" % [
			"abode g" if CaveAbode.is_abode(hr) else ("sect g" if bool(hr.get("sect", false)) else "res g"),
			CaveAbode.grade_of(hr), CaveAbode.used(hq, c), CaveAbode.slots(gd, CaveAbode.grade_of(hr))
		]
		st["final_realm"] = c.realm_index
		st["lt"] = c.linh_thach
		st["dan_dao"] = c.skill_level(Alchemy.SKILL)
		st["cause"] = c.death_cause
		st["tribulation"] = s.tribulation_enabled
		st["policy"] = policy
		st["edge"] = edge_on
		s.shutdown()
		return st


	## Executes one autoplay decision turn (handling mercy, events, breakthrough, and policy actions).
	func step(s: GameSession, st: Dictionary) -> void:
		var c: Character = s.player
		if s.has_pending_mercy():
			st["mercy_events"] = int(st.get("mercy_events", 0)) + 1
			st.use["mercy"] = int(st.use.get("mercy", 0)) + 1
			var mr: Dictionary = s.choose_mercy(false)
			if not bool(mr.get("ok", false)) and s.has_pending_mercy():
				s.choose_mercy(true)
			return
		if s.has_pending_event():
			st.events = int(st.events) + 1
			var chosen: int = best_choice(s)
			var er: Dictionary = s.choose(chosen)
			if not bool(er.get("ok", false)) and s.has_pending_event():
				var choices: Array = Array(s.pending_event.get("choices", []))
				for i in choices.size():
					if i != chosen and bool(s.choose(i).get("ok", false)):
						break
			return
		if policy == "bare":
			_step_bare(s, st)
			return
		if breakthrough_if_ready(s, st):
			return
		spend_points(s)
		if maybe_technique(s, st):
			return
		st.turn = int(st.turn) + 1
		if int(st.turn) % 8 == 0:
			equip_idle(s)
		if str(st.target) != "":
			travel_step(s, st)
			return
		var pl: Dictionary = plan(s)
		if gather(s, st, pl):
			return
		if c.location_id == c.home_id:
			if tend_field(s, pl):
				return
		elif not at_market_shop(s, st, pl) and not (bool(st.get("working", false)) and Advisor.can_work_here(s)):
			st.target = c.home_id
			return
		if maybe_shop(s, st, pl):
			return
		if craft(s, st, pl):
			return
		use_pills(s)
		if invest(s, st, pl):
			return
		if c.linh_thach < maxi(money_needed(s, pl), int(st.get("tech_price", 0))):
			if Advisor.can_work_here(s):
				st.use["mission"] = int(st.use.get("mission", 0)) + 1
				s.mission()
				return
			var work: String = Advisor.nearest_work_place(s)
			if work != "" and c.location_id == c.home_id and _can_target_place(s, st, work):
				st.target = work
				st["working"] = true
				return
		elif bool(st.get("working", false)) and c.location_id != c.home_id:
			st.working = false
			st.target = c.home_id
			return
		if int(st.turn) % 12 == 0 and int(s.db.get_record("places", c.location_id).get("danger", 9)) <= 2:
			st.use["explore"] = int(st.use.get("explore", 0)) + 1
			var ex: Dictionary = s.explore()
			if not bool(ex.get("ok", false)):
				st.use["cultivate"] = int(st.use.get("cultivate", 0)) + 1
				s.cultivate(1)
			return
		if policy == "ceiling" and c.location_id == c.home_id and not CultivationRules.at_bottleneck(c, gd):
			var sh: StatSheet = s.sheet()
			var left: float = CultivationRules.lifespan(c, gd, sh).total - c.age
			if left > 5.0:
				var cd: Dictionary = s.closed_door(1)
				if bool(cd.get("ok", false)):
					st.use["closed_door"] = int(st.use.get("closed_door", 0)) + 1
					return
		st.use["cultivate"] = int(st.use.get("cultivate", 0)) + 1
		s.cultivate(1)


	func _step_bare(s: GameSession, st: Dictionary) -> void:
		var c: Character = s.player
		if CultivationRules.at_bottleneck(c, gd):
			if not st.arrived.has(c.realm_index):
				st.arrived[c.realm_index] = c.age
			if CultivationRules.bare_attempt_left(c, gd):
				_attempt_breakthrough(s, st, false)
				return
		st.use["cultivate"] = int(st.use.get("cultivate", 0)) + 1
		s.cultivate(1)


	## Travel & Map rule 18 in play: an ingredient the plan says to gather at a wild herb ground:
	## travel there and explore until it is in hand. Returns true when it set a target or spent the turn.
	func gather(s: GameSession, st: Dictionary, pl: Dictionary) -> bool:
		for stt in pl.get("statuses", []):
			if not stt.has("gather_at") or bool(stt.get("ready", false)):
				continue
			var site: String = str(stt.gather_at)
			if s.player.location_id != site:
				if not _can_target_place(s, st, site):
					continue
				st.target = site
				return true
			st.use["gather"] = int(st.use.get("gather", 0)) + 1
			var r: Dictionary = s.explore()
			if not bool(r.get("ok", false)):
				st.use["cultivate"] = int(st.use.get("cultivate", 0)) + 1
				s.cultivate(1)
			return true
		return false


	## The next breakthrough: {recipe, tag, pill, statuses: [ingredient status]}.
	func plan(s: GameSession) -> Dictionary:
		var c: Character = s.player
		if c.realm_index >= gd.realms().size() - 1:
			return {}
		var tag: String = str(gd.realm(c.realm_index + 1).entry_requirement.item_tag)
		var recipe: Dictionary = Advisor.recipe_for_tag(gd, tag)
		var statuses: Array = []
		if not recipe.is_empty():
			for ing in recipe.ingredients:
				var stt: Dictionary = Advisor.ingredient_status(s, c, s.sheet(), ing)
				var hid: String = str(ing.herb) if Alchemy.is_herb_entry(ing) else Alchemy.basic_herb(gd, str(ing.element))
				stt["herb"] = hid
				stt["min_age"] = float(ing.get("min_age", gd.herb(hid).get("mature_years", 1.0)))
				statuses.append(stt)
		return {"recipe": recipe, "tag": tag, "pill": Advisor.best_pill(s, tag), "statuses": statuses}


	## Computes the exact unrounded breakthrough attempt odds (0.0..1.0) directly from rules,
	## eliminating prose scraping and %.0f%% zeroing (AC-BH-20, localization.md Rule 9).
	static func compute_breakthrough_odds(s: GameSession, c: Character, p_gd: GameData, sh: StatSheet) -> float:
		if c.realm_index >= p_gd.realms().size() - 1:
			return 0.0
		var next: Dictionary = p_gd.realm(c.realm_index + 1)
		var pill: Dictionary = Advisor.best_pill(s, str(next.entry_requirement.item_tag))
		var cond: Dictionary = CultivationRules.breakthrough_condition(c, p_gd, s.local_density(sh))
		var is_pill: bool = not pill.is_empty() and bool(cond.met)
		var rank: int = int(pill.quality) if is_pill else -1
		var talisman: bool = is_pill and s.talisman_available()
		var odds: float = CultivationRules.breakthrough_chance(c, p_gd, sh, rank, talisman).total
		var step_used: bool = c.cap_used.has("22") or c.cap_used.has("23")
		var left: float = CultivationRules.lifespan(c, p_gd, sh).total - c.age
		var tau: float = CultivationRules.talisman_value(p_gd) * CultivationRules.gate_factor(c, p_gd) if talisman else 0.0
		var held: int = int(pill.get("qty", 0)) if is_pill else 0
		if is_pill and c.has_capability(22) and not step_used and left < float(p_gd.capability(22).params.years_left):
			var s_guard: float = CultivationRules.guard_success(c, p_gd, held, odds - tau)
			odds = CultivationRules.q_desperate(p_gd, odds - tau, tau, s_guard) + tau
		return odds


	## Prefers a structured numeric `chance` field on [param out] when available, else uses [param pre_odds].
	static func resolve_breakthrough_odds(out: Dictionary, pre_odds: float) -> float:
		if out.has("chance") and (out["chance"] is float or out["chance"] is int):
			return float(out["chance"])
		return pre_odds


	func breakthrough_if_ready(s: GameSession, st: Dictionary) -> bool:
		var c: Character = s.player
		if not CultivationRules.at_bottleneck(c, gd):
			return false
		if not st.arrived.has(c.realm_index):
			st.arrived[c.realm_index] = c.age
		var tag: String = str(gd.realm(c.realm_index + 1).entry_requirement.item_tag)
		var has_pill: bool = not Advisor.best_pill(s, tag).is_empty()
		var sh: StatSheet = s.sheet()
		var left: float = CultivationRules.lifespan(c, gd, sh).total - c.age
		var met: bool = CultivationRules.breakthrough_condition(c, gd, s.local_density(sh)).met
		if has_pill and not met and left > 3.0:
			return chase_condition(s, st)
		if (not has_pill or not met) and left > 3.0:
			return false
		if (not has_pill or not met) and not CultivationRules.bare_attempt_left(c, gd):
			return false
		return _attempt_breakthrough(s, st, has_pill and met)


	func _attempt_breakthrough(s: GameSession, st: Dictionary, used_pill: bool) -> bool:
		var c: Character = s.player
		var before: int = c.realm_index
		var sh: StatSheet = s.sheet()
		var pre_odds: float = compute_breakthrough_odds(s, c, gd, sh)
		st.bt_attempts = int(st.bt_attempts) + 1
		var out: Dictionary = s.breakthrough(true)
		if bool(out.get("ok", false)):
			var rec_odds: float = resolve_breakthrough_odds(out, pre_odds)
			if not st.odds.has(before):
				st.odds[before] = []
			st.odds[before].append(rec_odds)
		if not st.first_lines.has(before):
			st.first_lines[before] = out.get("lines", [])
		if c.realm_index > before:
			st.reached[c.realm_index] = c.age
			st.pill_sources.append("pill" if used_pill else "no pill")
		return true


	## Extracts the canonical place_kinds array for the `don_ngo` enlightenment event (AC-BH-21).
	static func don_ngo_place_kinds(p_gd: GameData) -> Array:
		var tpls: Array = Array(p_gd.event_templates().get("templates", []))
		for t in tpls:
			if t is Dictionary and str((t as Dictionary).get("id", "")) == "don_ngo":
				var td: Dictionary = t
				var kinds: Array = Array(td.get("place_kinds", []))
				if not kinds.is_empty():
					return kinds
				return Array(td.get("place_types", []))
		return []


	## Goes after the realm condition: a place with enough qi for Core Formation, or a place where
	## enlightenment can come for the Deity Transformation insight. Heart demon is waited for.
	func chase_condition(s: GameSession, st: Dictionary) -> bool:
		var c: Character = s.player
		if c.realm_index >= gd.realms().size() - 1:
			return false
		var cond: Variant = gd.realm(c.realm_index + 1).entry_requirement.get("condition")
		if cond == null or str(st.target) != "":
			return false
		match str(cond.type):
			"density_min":
				var dest: String = nearest_place(s, func(p): return s.place_density(str(p.id)) >= float(cond.value), st)
				if dest != "":
					st.target = dest
					return true
			"insight":
				var kinds: Array = don_ngo_place_kinds(gd)
				if kinds.is_empty():
					return false
				var here_p: Dictionary = s.db.get_record("places", c.location_id)
				if kinds.has(EventConditions.place_kind_of(here_p, gd)):
					st.use["seek_insight"] = int(st.use.get("seek_insight", 0)) + 1
					var ex: Dictionary = s.explore()
					if not bool(ex.get("ok", false)):
						st.use["cultivate"] = int(st.use.get("cultivate", 0)) + 1
						s.cultivate(1)
					return true
				var dest: String = nearest_place(s, func(p): return kinds.has(EventConditions.place_kind_of(p, gd)), st)
				if dest != "":
					st.target = dest
					return true
		return false


	func _is_unreachable(st: Dictionary, pid: String, year: int) -> bool:
		var u: Dictionary = st.get("unreachable", {})
		return u.has(pid) and int(u[pid]) == year


	func _can_target_place(s: GameSession, st: Dictionary, pid: String) -> bool:
		if pid == "":
			return false
		if _is_unreachable(st, pid, s.year):
			return false
		if s.knowledge != null and not s.knowledge.knows_place(pid):
			return false
		var p: Dictionary = s.db.get_record("places", pid)
		if p.is_empty() or bool(p.get("sealed", false)):
			return false
		return true


	func nearest_place(s: GameSession, keep: Callable, st: Dictionary = {}) -> String:
		var here: String = s.player.location_id
		if s.knowledge != null:
			var at: Dictionary = s.db.get_record("places", here)
			if not at.is_empty() and keep.call(at):
				return ""
			var has_at_tile: bool = at.has("tile") and (at.tile is Array) and (at.tile as Array).size() >= 2
			var best: String = ""
			var best_d: int = 1 << 30
			for pid in s.knowledge.places:
				var sid: String = str(pid)
				if sid == here or _is_unreachable(st, sid, s.year):
					continue
				var p: Dictionary = s.db.get_record("places", sid)
				if p.is_empty() or bool(p.get("sealed", false)) or not keep.call(p):
					continue
				if not has_at_tile or not p.has("tile") or not (p.tile is Array) or (p.tile as Array).size() < 2:
					if best == "":
						best = sid
					continue
				var d: int = maxi(absi(int(p.tile[0]) - int(at.tile[0])), absi(int(p.tile[1]) - int(at.tile[1])))
				if d < best_d:
					best_d = d
					best = sid
			return best
		var seen: Dictionary = {here: true}
		var queue: Array = [here]
		while not queue.is_empty():
			var cur: String = queue.pop_front()
			var cur_p: Dictionary = s.db.get_record("places", cur)
			if cur_p.is_empty():
				continue
			if not bool(cur_p.get("sealed", false)) and not _is_unreachable(st, cur, s.year) and keep.call(cur_p):
				return "" if cur == here else cur
			for l in cur_p.get("links", []):
				var nxt: String = str(l.to)
				if not seen.has(nxt):
					seen[nxt] = true
					queue.append(nxt)
		return ""


	## Rule 18 in play: moves to a main method that reaches the next realm, restricting market scan
	## to known, unsealed, reachable places so continent worlds never livelock (AC-BH-20).
	func maybe_technique(s: GameSession, st: Dictionary) -> bool:
		var c: Character = s.player
		if str(st.target) != "":
			return false
		var at_top: bool = CultivationRules.at_great_perfection(c, gd)
		var want: int = CongPhap.par_tier(gd, mini(c.realm_index + (1 if at_top else 0), gd.realms().size() - 1))
		var main: Dictionary = CongPhap.main_entry(c)
		if not main.is_empty() and int(main.def.tier) >= want:
			st.tech_price = 0
			return false
		for key in c.techniques.keys():
			var e: Dictionary = c.techniques[key]
			if str(e.def.tech_kind) == "main" and int(e.def.tier) >= want and CongPhap.usable(c, e.def):
				s.set_slot("main", 0, str(key))
				st.tech_price = 0
				return false
		var best: Dictionary = {}
		var best_p: float = -1.0
		var best_place: String = ""
		for place in s.db.all("places"):
			if not bool(place.get("market", false)):
				continue
			var pid: String = str(place.id)
			if pid != c.location_id and not _can_target_place(s, st, pid):
				continue
			for it in s.market.stock(pid):
				if it.kind != "cong_phap" or int(it.tier) < want or str(it.tech_kind) != "main" or not CongPhap.usable(c, it):
					continue
				var p: float = CongPhap.avg_purity(c, it)
				if p > best_p:
					best_p = p
					best = it
					best_place = pid
		if best.is_empty() or best_p <= 0.0:
			st.tech_price = 0
			return false
		var price: int = s.market.buy_price(c, s.sheet(), best)
		st["tech_price"] = price
		if c.linh_thach < price:
			return false
		if c.location_id != best_place:
			st.target = best_place
			return true
		if s.buy(best.id).ok:
			var mine: Array = s.db.items_of(c.id).filter(func(i): return i.kind == "cong_phap" and i.get("tech_id", "") == best.tech_id)
			if not mine.is_empty():
				s.learn(mine[0].id)
				s.set_slot("main", 0, str(best.tech_id))
			st.tech_price = 0
		return false


	func spend_points(s: GameSession) -> void:
		var c: Character = s.player
		while c.tree_points > 0:
			var best: int = -1
			var best_score: float = -INF
			for nid in tree.frontier(c, gd):
				if not tree.can_allocate(c, nid, gd).ok:
					continue
				var nb_vals: Array = tree.neighbors(nid).map(func(n): return node_value(n, c))
				var nb_max: float = float(nb_vals.max()) if not nb_vals.is_empty() else 0.0
				var sc: float = node_value(nid, c) + 0.5 * nb_max
				if sc > best_score:
					best_score = sc
					best = nid
			if best == -1 or not s.tree_allocate(best, false).ok:
				return


	func node_value(nid: int, c: Character) -> float:
		var nd: Dictionary = tree.node(nid)
		var scale: float = tree.node_scale(nid, c.linh_can, gd)
		var v: float = 0.0
		for m in nd.get("mods", []):
			v += float(TREE_WEIGHTS.get(str(m.stat), 0.2)) * float(m.value) * scale
		return v


	## Plants, harvests and transplants for the breakthrough plan; fills spare plots with
	## cheap herbs for Đan Đạo training. Returns true when it did something (free actions).
	func tend_field(s: GameSession, pl: Dictionary) -> bool:
		var c: Character = s.player
		var acted: bool = false
		var plan_herbs: Array = pl.get("statuses", []).map(func(x): return x.herb)
		for p in s.field.planted(c).keys():
			var h: Dictionary = s.field.planted(c)[p]
			if not plan_herbs.has(h.template) and float(h.age) >= float(gd.herb(h.template).mature_years):
				acted = s.harvest(int(p)).ok or acted
		for stt in plan(s).get("statuses", []):
			var cmd: String = str(stt.command)
			if cmd.begins_with("harvest "):
				acted = s.harvest(int(cmd.get_slice(" ", 1))).ok or acted
			elif cmd.begins_with("plant ") and c.linh_thach >= int(gd.herb(stt.herb).seed_price):
				acted = s.plant(cmd.get_slice(" ", 1)).ok or acted
		var ages: Dictionary = {}
		for ing in pl.get("recipe", {}).get("ingredients", []):
			if Alchemy.is_herb_entry(ing):
				ages[ing.herb] = float(ing.min_age)
			else:
				var basic: String = Alchemy.basic_herb(gd, str(ing.element))
				if basic != "":
					ages[basic] = float(gd.herb(basic).get("mature_years", 1.0))
		for p in s.field.planted(c).keys():
			var h2: Dictionary = s.field.planted(c)[p]
			if ages.has(h2.template) and float(h2.age) >= float(ages[h2.template]):
				acted = s.harvest(int(p)).ok or acted
		var recipe: Dictionary = pl.get("recipe", {})
		while not recipe.is_empty() and s.field.free_plot(c, s.sheet()) != -1:
			var herb: String = Advisor.next_plant(s, recipe, CFG_RECIPES)
			if Advisor.next_plant(s, recipe, 1) == "" and c.skill_level(Alchemy.SKILL) < int(recipe.min_level) + 1:
				herb = "ngung_khi_thao" if s.field.planted(c).values().filter(func(h): return h.template == "ngung_khi_thao").is_empty() else herb
			if herb == "" or c.linh_thach < int(gd.herb(herb).seed_price) or not s.plant(herb).ok:
				break
			acted = true
		return acted


	func craft(s: GameSession, st: Dictionary, pl: Dictionary) -> bool:
		var c: Character = s.player
		var recipe: Dictionary = pl.get("recipe", {})
		if not recipe.is_empty():
			if s.alchemy.find_ingredients(c, recipe).ok and c.skill_level(Alchemy.SKILL) + 1 >= int(recipe.min_level) and c.linh_thach >= s.alchemy.fuel(recipe):
				if s.craft(recipe.id).ok:
					st.crafts = int(st.crafts) + 1
					return true
		var want: int = int(recipe.get("min_level", 1)) + 1
		st.use["crafttry"] = int(st.use.get("crafttry", 0)) + 1
		if c.skill_level(Alchemy.SKILL) >= want:
			return false
		for rid in ["hoang_long_dan", "tu_khi_dan"]:
			var r: Dictionary = gd.recipe(rid)
			if r.is_empty():
				continue
			if c.skill_level(Alchemy.SKILL) + 1 >= int(r.min_level) and s.alchemy.find_ingredients(c, r).ok and not reserved(pl, r) and c.linh_thach >= s.alchemy.fuel(r):
				if s.craft(rid).ok:
					st.crafts = int(st.crafts) + 1
					return true
		return false


	## True when a training recipe would eat an explicit main herb the breakthrough plan needs.
	## Element-value entries (basic regrowable herbs) no longer deadlock Gate-3 Alchemy training (AC-BH-28).
	func reserved(pl: Dictionary, r: Dictionary) -> bool:
		var explicit_herbs: Array = []
		for ing in pl.get("recipe", {}).get("ingredients", []):
			if Alchemy.is_herb_entry(ing):
				explicit_herbs.append(str(ing.herb))
		if explicit_herbs.is_empty():
			return false
		for ing in r.get("ingredients", []):
			for hid in Alchemy.entry_herbs(gd, ing):
				if explicit_herbs.has(hid):
					return true
		return false


	func invest(s: GameSession, st: Dictionary, pl: Dictionary) -> bool:
		var c: Character = s.player
		var reserve: int = money_needed(s, pl) + s.formations.upkeep(c) * 5 + int(st.get("tech_price", 0))
		if c.location_id == c.home_id and home_up(s, reserve):
			st.builds = int(st.builds) + 1
			return true
		if c.location_id == c.home_id:
			for fid in ["thanh_moc", "tu_linh", "ho_son"]:
				var ck: Dictionary = s.formations.can_build(c, fid)
				if ck.ok and c.linh_thach - int(ck.cost.lt) >= reserve + int(ck.cost.lt) / 2:
					st.builds = int(st.builds) + 1
					s.formation_build(fid)
					return true
		var base: String = "phi_kiem"
		var rk: Dictionary = s.refinery.check(c, base, c.realm_index)
		if rk.ok and c.linh_thach - int(rk.fuel) >= reserve * 2:
			st.refines = int(st.refines) + 1
			s.refine(base, c.realm_index)
			return true
		return false


	func home_up(s: GameSession, reserve: int) -> bool:
		var c: Character = s.player
		var home: Dictionary = s.db.get_record("places", c.home_id)
		var qi: Dictionary = home.get("qi", {})
		var rec: Dictionary = CaveAbode.home_rec(qi, c.id)
		if rec.is_empty() or bool(rec.get("sect", false)):
			return false
		var g: int = CaveAbode.grade_of(rec)
		var blocked: bool = CaveAbode.used(qi, c) >= CaveAbode.slots(s.gd, g)
		for fid in c.formations:
			var fmax: int = int(s.formations.def(fid).max_level)
			if int(c.formations[fid]) >= CaveAbode.ceiling(s.gd, g, fmax) and CaveAbode.ceiling(s.gd, g, fmax) < fmax:
				blocked = true
		if not blocked or g >= 5:
			return false
		if CaveAbode.is_abode(rec):
			var cost: int = CaveAbode.grade_cost(s.gd, g + 1, c.realm_index)
			if g + 1 <= CaveAbode.top_grade(s.gd, c.realm_index) and c.linh_thach - cost >= reserve * 2:
				return bool(s.raise_abode().ok)
			return false
		if c.linh_thach < reserve * 2:
			return false
		return bool(s.take_residence(g + 1, true).ok)


	func equip_idle(s: GameSession) -> void:
		var c: Character = s.player
		var idle: Array = s.db.items_of(c.id).filter(func(i): return i.kind == "artifact" and not c.equipped.has(i.id))
		for it in idle:
			s.equip(it.id)


	func use_pills(s: GameSession) -> void:
		var c: Character = s.player
		for it in s.db.items_of(c.id):
			if it.kind != "pill":
				continue
			var rec: Dictionary = gd.recipe(str(it.get("template", "")))
			if rec.is_empty() or not rec.has("effect"):
				continue
			var fx: Dictionary = rec.effect
			var use: bool = false
			match str(fx.type):
				"tu_vi":
					use = c.dan_doc < 40.0 and not CultivationRules.at_bottleneck(c, gd)
				"dan_doc":
					use = c.dan_doc >= 50.0
				"heal_pct":
					use = c.vitality < 0.5
				"tam_ma":
					use = c.tam_ma >= 18.0
				"lifespan", "stat":
					use = true
			if use:
				s.use_item(it.id)
				return


	func maybe_shop(s: GameSession, st: Dictionary, pl: Dictionary) -> bool:
		if pl.is_empty() or s.year < int(st.next_trip_year) or not pl.pill.is_empty():
			return false
		var need: bool = false
		for stt in pl.statuses:
			if not stt.ready and stt.command == "" and not str(stt.text).contains("growing"):
				need = true
		if not need:
			return false
		var market: String = nearest_market(s, st)
		if market == "":
			return false
		st.target = market
		st.trips = int(st.trips) + 1
		st.next_trip_year = s.year + 3
		return true


	func at_market_shop(s: GameSession, _st: Dictionary, pl: Dictionary) -> bool:
		var place: Dictionary = s.db.get_record("places", s.player.location_id)
		if not bool(place.get("market", false)) or pl.is_empty():
			return false
		var sh: StatSheet = s.sheet()
		var bought: int = 0
		for it in s.market.stock(place.id):
			if it.kind == "material" and bought < 3 and s.market.buy_price(s.player, sh, it) * 4 <= s.player.linh_thach - money_needed(s, pl):
				if s.buy(it.id).ok:
					bought += 1
		for it in s.market.stock(place.id):
			var price: int = s.market.buy_price(s.player, sh, it)
			if price > s.player.linh_thach:
				continue
			if it.kind == "pill":
				var rec: Dictionary = gd.recipe(str(it.get("template", "")))
				if not rec.is_empty() and str(rec.get("effect", {}).get("tag", "")) == pl.tag:
					s.buy(it.id)
					return false
			for stt in pl.statuses:
				if it.kind == "herb" and it.template == stt.herb and not stt.ready:
					s.buy(it.id)
					return false
		return false


	func travel_step(s: GameSession, st: Dictionary) -> void:
		st.use["travel"] = int(st.use.get("travel", 0)) + 1
		var dest: String = str(st.target)
		if s.knowledge != null:
			var r: Dictionary = s.travel(dest)
			if not bool(r.get("ok", false)):
				var u: Dictionary = st.get("unreachable", {})
				u[dest] = s.year
				st["unreachable"] = u
				st.target = ""
			elif s.player.location_id == dest:
				st.target = ""
			return
		var hop: String = Advisor.next_hop(s, s.player.location_id, dest)
		if hop == "":
			var u2: Dictionary = st.get("unreachable", {})
			u2[dest] = s.year
			st["unreachable"] = u2
			st.target = ""
			return
		var r2: Dictionary = s.travel(hop)
		if not bool(r2.get("ok", false)):
			var u3: Dictionary = st.get("unreachable", {})
			u3[dest] = s.year
			st["unreachable"] = u3
			st.target = ""
			return
		if s.player.location_id == dest:
			st.target = ""


	func nearest_market(s: GameSession, st: Dictionary = {}) -> String:
		if s.knowledge != null:
			return nearest_place(s, func(p): return str(p.id) != s.player.location_id and bool(p.get("market", false)), st)
		var seen: Dictionary = {s.player.location_id: true}
		var queue: Array = [s.player.location_id]
		while not queue.is_empty():
			var cur: String = queue.pop_front()
			var rec: Dictionary = s.db.get_record("places", cur)
			if rec.is_empty():
				continue
			if cur != s.player.location_id and bool(rec.get("market", false)) and not _is_unreachable(st, cur, s.year):
				return cur
			for l in rec.get("links", []):
				var nxt: String = str(l.to)
				if not seen.has(nxt):
					seen[nxt] = true
					queue.append(nxt)
		return ""


	func money_needed(s: GameSession, pl: Dictionary) -> int:
		var need: int = 20
		if not pl.get("recipe", {}).is_empty():
			need = maxi(need, s.alchemy.fuel(pl.recipe) + 5)
		for stt in pl.get("statuses", []):
			if str(stt.command).begins_with("plant "):
				need = maxi(need, int(gd.herb(stt.herb).seed_price) + 5)
			elif stt.has("price") and not stt.ready:
				need = maxi(need, int(stt.price))
		return need


	func best_choice(s: GameSession) -> int:
		var choices: Array = Array(s.pending_event.get("choices", []))
		if choices.is_empty():
			return 0
		var best: int = choices.size() - 1
		var best_v: float = -INF
		for i in choices.size():
			var o: Dictionary = Advisor.choice_odds(s, i)
			if not o.ok:
				continue
			var ch: Dictionary = choices[i]
			var p: float = 1.0 if float(o.chance) < 0.0 else float(o.chance)
			var v: float = fx_value(s, ch.get("always", [])) + p * fx_value(s, ch.success.effects) + (1.0 - p) * fx_value(s, ch.get("failure", {}).get("effects", []))
			if v > best_v:
				best_v = v
				best = i
		return best


	func fx_value(s: GameSession, effects: Array) -> float:
		var c: Character = s.player
		var v: float = 0.0
		for fx in effects:
			match str(fx.type):
				"linh_thach":
					v += float(fx.get("amount", 0))
				"tu_vi":
					v += float(fx.get("amount", 0)) * 0.5
				"herb", "material", "cong_phap":
					v += 30.0
				"artifact", "talisman":
					v += 60.0
				"pill":
					v += 50.0
				"tree_point":
					v += 80.0 * float(fx.get("amount", 1))
				"insight":
					v += 500.0 if c.realm_index == gd.realm_index("nguyen_anh") else 0.0
				"breakthrough_pill", "plan_herb", "treasure":
					v += 1000.0
				"khi_huyet_loss_pct":
					v -= float(fx.get("amount", 0)) * (4.0 if c.vitality < 0.5 else 1.0)
				"tam_ma", "dan_doc":
					v -= float(fx.get("amount", 0)) * 2.0
				"relationship":
					v += float(fx.get("amount", 0)) * 0.2
		return v


	# --- Report formatting ----------------------------------------------------------------

	func row_text(r: Dictionary) -> String:
		var ages: PackedStringArray = PackedStringArray()
		for ri in range(1, gd.realms().size()):
			ages.append("%-5s %5s" % [gd.realm(ri).name.substr(0, 5), ("%.0f" % r.reached[ri]) if r.reached.has(ri) else "—"])
		return "use %s cause %s\nseed %4d %-8s %-36s %s | died %3.0f %-22s | LT now %6d max %7d | Đan Đạo %d | ev %3d mercy %d bt %d crafts %3d trips %d trận %d khí %d home %s %s" % [
			str(r.use), str(r.cause), r.seed, r.origin, str(r.root).substr(0, 36), " · ".join(ages),
			r.death_age, r.final, r.lt, r.max_lt, r.dan_dao, r.events, int(r.get("mercy_events", 0)),
			r.bt_attempts, r.crafts, r.trips, r.builds, r.refines, str(r.get("home", "?")), ",".join(r.pill_sources)
		]


	func build_summary(rows: Array, origins: Array, elapsed_s: float = 0.0) -> Dictionary:
		var realms_n: int = gd.realms().size()
		var per_gate: Array = []
		var attempts_by_gate: Array = []
		for ri in range(0, realms_n - 1):
			var arrived: int = rows.filter(func(r): return r.arrived.has(ri)).size()
			var crossed: int = rows.filter(func(r): return r.reached.has(ri + 1)).size()
			per_gate.append({
				"gate": ri,
				"from_realm": str(gd.realm(ri).name),
				"to_realm": str(gd.realm(ri + 1).name),
				"arrived": arrived,
				"crossed": crossed,
				"rate": float(crossed) / maxf(float(arrived), 1.0),
			})
			var all_odds: Array = []
			var lives: int = 0
			for r in rows:
				if r.odds.has(ri):
					all_odds.append_array(r.odds[ri])
					lives += 1
			var mean_o: float = 0.0
			var max_o: float = 0.0
			if not all_odds.is_empty():
				for x in all_odds:
					mean_o += float(x)
				mean_o /= float(all_odds.size())
				max_o = float(all_odds.max())
			attempts_by_gate.append({
				"gate": ri,
				"realm": str(gd.realm(ri).name),
				"attempts": all_odds.size(),
				"lives": lives,
				"mean_odds": mean_o,
				"max_odds": max_o,
			})
		var reached: Array = []
		reached.resize(realms_n)
		reached.fill(0)
		reached[0] = rows.size()
		for r in rows:
			for ri in range(1, realms_n):
				if r.reached.has(ri):
					reached[ri] = int(reached[ri]) + 1
		var per_step: Array = []
		for ri in range(1, realms_n):
			var prev: int = int(reached[ri - 1])
			var cur: int = int(reached[ri])
			per_step.append({
				"realm_index": ri,
				"realm": str(gd.realm(ri).name),
				"reached": cur,
				"from": prev,
				"rate": float(cur) / maxf(float(prev), 1.0),
			})
		var by_origin: Dictionary = {}
		for o in origins + ["all"]:
			var sel: Array = rows.filter(func(r): return o == "all" or r.origin == o)
			var realm_meds: Dictionary = {}
			for ri in range(1, realms_n):
				var got: Array = sel.filter(func(r): return r.reached.has(ri)).map(func(r): return float(r.reached[ri]))
				realm_meds[str(ri)] = {"count": got.size(), "median_age": median_text(got)}
			by_origin[str(o)] = {
				"n": sel.size(),
				"realms": realm_meds,
				"death_median": median_text(sel.map(func(r): return float(r.death_age))),
				"max_lt_median": median_text(sel.map(func(r): return float(r.max_lt))),
			}
		return {
			"probe": "autoplay",
			"policy": policy,
			"edge": edge_on,
			"tribulation": tribulation_on,
			"ratings": ratings_on,
			"world_size": world_size,
			"lives_count": rows.size(),
			"elapsed_s": elapsed_s,
			"per_gate": per_gate,
			"attempts_by_gate": attempts_by_gate,
			"per_step": per_step,
			"by_origin": by_origin,
		}


	func format_summary_lines(rows: Array, origins: Array, summary: Dictionary) -> PackedStringArray:
		var out: PackedStringArray = PackedStringArray()
		out.append("Summary (median ages; n = lives; edge %s; tribulation %s; policy %s; world %d):" % [
			"on" if edge_on else "off", "on" if tribulation_on else "off", policy, world_size
		])
		var gates: PackedStringArray = PackedStringArray()
		for g in summary.per_gate:
			gates.append("%s→%s %d/%d = %.0f%%" % [
				str(g.from_realm), str(g.to_realm), int(g.crossed), int(g.arrived), 100.0 * float(g.rate)
			])
		out.append("  per gate (crossed / arrived at a full bar): " + " · ".join(gates))
		for a in summary.attempts_by_gate:
			var ri: int = int(a.gate)
			if int(a.attempts) > 0:
				out.append("  attempts at %s: %d in %d lives, mean odds %.2f%%, max %.2f%%" % [
					str(a.realm), int(a.attempts), int(a.lives), 100.0 * float(a.mean_odds), 100.0 * float(a.max_odds)
				])
				var ex: Array = rows.filter(func(r): return r.first_lines.has(ri))
				if not ex.is_empty():
					out.append("    first attempt breakdown (seed %d %s): %s" % [
						ex[0].seed, ex[0].origin, " | ".join(Array(ex[0].first_lines[ri]).slice(0, 14))
					])
		var steps: PackedStringArray = PackedStringArray()
		for st_e in summary.per_step:
			steps.append("%s %d/%d = %.0f%%" % [str(st_e.realm), int(st_e.reached), int(st_e.from), 100.0 * float(st_e.rate)])
		out.append("  per step: " + " · ".join(steps))
		var realms_n: int = gd.realms().size()
		for o in origins + ["all"]:
			var sel: Array = rows.filter(func(r): return o == "all" or r.origin == o)
			var line: String = "  %-8s n %2d" % [o, sel.size()]
			for ri in range(1, realms_n):
				var got: Array = sel.filter(func(r): return r.reached.has(ri)).map(func(r): return float(r.reached[ri]))
				line += " | %s %2d/%d at %s" % [gd.realm(ri).name, got.size(), sel.size(), median_text(got)]
			line += " | death %s | max LT %s" % [
				median_text(sel.map(func(r): return float(r.death_age))),
				median_text(sel.map(func(r): return float(r.max_lt)))
			]
			out.append(line)
		return out


	func format_json(rows: Array, summary: Dictionary) -> String:
		var clean_lives: Array = []
		for r in rows:
			var reached_str := {}
			for k in r.reached:
				reached_str[str(k)] = float(r.reached[k])
			var arrived_str := {}
			for k in r.arrived:
				arrived_str[str(k)] = float(r.arrived[k])
			var odds_str := {}
			for k in r.odds:
				odds_str[str(k)] = Array(r.odds[k])
			clean_lives.append({
				"seed": int(r.seed),
				"origin": str(r.origin),
				"root": str(r.root),
				"elements": float(r.elements),
				"final_realm": int(r.final_realm),
				"final": str(r.final),
				"death_age": float(r.death_age),
				"lt": int(r.lt),
				"max_lt": int(r.max_lt),
				"dan_dao": int(r.dan_dao),
				"events": int(r.events),
				"mercy_events": int(r.get("mercy_events", 0)),
				"bt_attempts": int(r.bt_attempts),
				"crafts": int(r.crafts),
				"trips": int(r.trips),
				"builds": int(r.builds),
				"refines": int(r.refines),
				"home": str(r.get("home", "")),
				"cause": str(r.cause),
				"reached": reached_str,
				"arrived": arrived_str,
				"odds": odds_str,
			})
		return JSON.stringify({"summary": summary, "lives": clean_lives})


	func format_tsv(rows: Array) -> String:
		var out: PackedStringArray = PackedStringArray()
		out.append("seed\torigin\tpolicy\tedge\ttribulation\telements\tfinal_realm\tdeath_age\tlt\tmax_lt\tdan_dao\tevents\tmercy_events\tbt_attempts\tcrafts\ttrips\tcause\tr1_age\tr2_age\tr3_age\tr4_age")
		for r in rows:
			var r_ages: Array = []
			for ri in [1, 2, 3, 4]:
				r_ages.append(("%.2f" % float(r.reached[ri])) if r.reached.has(ri) else "")
			out.append("%d\t%s\t%s\t%s\t%s\t%.2f\t%d\t%.2f\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%s\t%s\t%s\t%s\t%s" % [
				int(r.seed), str(r.origin), str(r.get("policy", policy)),
				"on" if bool(r.get("edge", edge_on)) else "off",
				"on" if bool(r.get("tribulation", tribulation_on)) else "off",
				float(r.elements), int(r.final_realm), float(r.death_age),
				int(r.lt), int(r.max_lt), int(r.dan_dao), int(r.events),
				int(r.get("mercy_events", 0)), int(r.bt_attempts), int(r.crafts),
				int(r.trips), str(r.cause).replace("\t", " "),
				r_ages[0], r_ages[1], r_ages[2], r_ages[3]
			])
		return "\n".join(out)


	static func median_text(v: Array) -> String:
		if v.is_empty():
			return "—"
		var a: Array = v.duplicate()
		a.sort()
		return "%.0f" % a[a.size() / 2]
