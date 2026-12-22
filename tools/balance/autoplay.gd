extends SceneTree
## Balance probe: plays whole lives through the [GameSession] API with a competent policy
## driven by [Advisor] (the same goals the player sees) and prints when each realm was
## reached. It reports observations for tuning; it is not a test and judges nothing.
##
##   Godot_console.exe --headless --path . -s res://tools/balance/autoplay.gd -- \
##       [--seeds 101,202,303] [--origins tan_tu,gia_toc,tong_mon] [--elements 0|1..5]
##       [--edge on|off] [--perk any|<id>] [--dao <id>] [--ratings off|on] [--tribulation on|off]
##       [--policy competent|bare|ceiling] [--world 300] [--max-turns 14000] [--max-age 0]
##       [--verbose] [--json | --tsv]
##
## Exported QA binary mode (via AppBootstrap):
##   TenThousandDaosQA.exe --headless -- --headless-qa=autoplay [same flags...]
##
## --ratings off (default) turns Power Rankings off: its season fights feed no breakthrough odds.
## --tribulation off disables Heavenly Tribulation (#22) to isolate Gate-3 breakthrough conversion.
## --policy competent|bare|ceiling selects the macro fixture policy (canh-gioi.md AC-CG-40b/60).
## --edge off plays baseline lives (no thiên mệnh, no starting items, no cơ duyên) to tune
## the 3-in-10 baseline; --edge on (default) plays the main character with a random perk.
## --dao <id> steers Way glimpses and Way point allocation toward the named Way from dao.json
## (unlocking it via its R1+ glimpse slot when eligible, dao.md AC-DAO-10); empty by default.
## --elements N plays Tự Định characters with N elements at purity 60 and all thiên phú 50,
## isolating the linh căn curve; 0 (default) rolls characters like Thiên Định.

const TREE_WEIGHTS := {
	"cultivation_speed_pct": 3.0, "cultivation_speed_per_element_pct": 3.0, "breakthrough_chance": 3.0,
	"alchemy_success": 2.0, "herb_growth_pct": 2.0, "lifespan_years": 0.5, "lifespan_pct": 2.0,
	"field_plots": 0.0, "pill_effect_pct": 1.0, "dan_doc_resist_pct": 0.5, "tam_ma_resist_pct": 0.5,
	"resist_pct": 0.005,
}
const MAX_TURNS := 14000
## Safety cap on consecutive non-season-advancing free actions within a single season.
const MAX_FREE_ACTIONS_PER_SEASON := 16
## Brews the plant plan keeps planted ahead.
const CFG_RECIPES := 4
const VALID_POLICIES := ["competent", "bare", "ceiling"]
const HERB_FIT_RELOCATE_MIN := 0.45
const PERK_PRIORITY := [
	"dao_cot", "to_truyen_linh_dien", "dan_tam", "co_ngoc_tan_hon",
	"tho_nguyen", "linh_can_thuan_tinh", "bat_diet_dao_tam", "thien_do_ky_duyen",
]
const WAY_CATEGORY_WEIGHTS := {
	"life": 15.0, "craft": 14.0, "heaven": 12.0, "element": 10.0,
	"defense": 8.0, "soul": 6.0, "arms": 5.0, "arts": 5.0, "rules": 4.0, "companion": 3.0,
}


func _init() -> void:
	quit(run_from_args(OS.get_cmdline_user_args()))


## Public entrypoint invoked by `_init()` and by `AppBootstrap` (`-- --headless-qa=autoplay ...`).
## Returns a process exit code (`0` = OK, `1` = data/--dao error, `2` = invalid --origins).
static func run_from_args(args: PackedStringArray) -> int:
	var cfg: Dictionary = parse_args(args)
	var gd := GameData.load_from(str(cfg.data_dir))
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		return 1
	apply_overrides(gd, cfg)
	gd.setup(gd.registry)
	gd.freeze()
	var origin_chk: Dictionary = validate_origins(gd, cfg.origins)
	if not bool(origin_chk.get("ok", false)):
		printerr("ARG ERROR: " + str(origin_chk.get("error", "")))
		return 2
	var dao_chk: Dictionary = validate_dao_id(gd, str(cfg.get("dao_id", "")))
	if not bool(dao_chk.get("ok", false)):
		printerr("ARG ERROR: " + str(dao_chk.get("error", "")))
		return 1
	var tree := DaoDoTree.load_map(gd)
	var runner := Runner.new(gd, tree, cfg)
	var rows: Array = []
	var started: int = Time.get_ticks_msec()
	var quiet_prose: bool = bool(cfg.json) or bool(cfg.tsv)
	for seed_v in cfg.seeds:
		var seed_rows: Array = runner.run_seed(int(seed_v), cfg.origins, int(cfg.elements))
		for row in seed_rows:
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
	return 0


## Parses CLI arguments safely without crashing on empty or missing values.
static func parse_args(args: PackedStringArray) -> Dictionary:
	var seeds_flag: String = "--seeds" if args.has("--seeds") else ("--seed" if args.has("--seed") else "--seeds")
	var raw_seeds: Array = _list_arg(args, seeds_flag, "101,202,303,404,505,606")
	var seeds: Array = []
	for x in raw_seeds:
		var sx: String = str(x).strip_edges()
		if sx.is_valid_int():
			seeds.append(int(sx))
	if seeds.is_empty():
		seeds = [101, 202, 303, 404, 505, 606]
	var origins_flag: String = "--origins" if args.has("--origins") else ("--origin" if args.has("--origin") else "--origins")
	var origins: Array = _list_arg(args, origins_flag, "tan_tu,gia_toc,tong_mon")
	if origins.is_empty():
		origins = ["tan_tu", "gia_toc", "tong_mon"]
	var raw_el: String = _scalar_arg(args, "--elements", "0")
	var elements: int = maxi(0, int(raw_el) if raw_el.is_valid_int() else 0)
	var raw_edge: String = _scalar_arg(args, "--edge", "on").to_lower()
	var raw_ratings: String = _scalar_arg(args, "--ratings", "off").to_lower()
	var raw_trib: String = _scalar_arg(args, "--tribulation", "on").to_lower()
	var raw_perk: String = _scalar_arg(args, "--perk", "any")
	var perk_id: String = "" if raw_perk == "any" else raw_perk
	var raw_dao: String = _scalar_arg(args, "--dao", "").strip_edges()
	var dao_id: String = "" if (raw_dao.to_lower() == "any" or raw_dao.to_lower() == "none") else raw_dao
	var raw_policy: String = _scalar_arg(args, "--policy", "competent").to_lower()
	var policy: String = raw_policy if VALID_POLICIES.has(raw_policy) else "competent"
	var raw_world: String = _scalar_arg(args, "--world", "300")
	var world_size: int = maxi(0, int(raw_world) if raw_world.is_valid_int() else 300)
	var raw_turns: String = _scalar_arg(args, "--max-turns", str(MAX_TURNS))
	var max_turns: int = maxi(1, int(raw_turns) if raw_turns.is_valid_int() else MAX_TURNS)
	var raw_max_age: String = _scalar_arg(args, "--max-age", "0")
	var max_age: float = maxf(0.0, float(raw_max_age) if raw_max_age.is_valid_float() else 0.0)
	return {
		"seeds": seeds,
		"origins": origins,
		"elements": elements,
		"edge_on": raw_edge != "off" and raw_edge != "false",
		"perk_id": perk_id,
		"dao_id": dao_id,
		"ratings_on": raw_ratings == "on" or raw_ratings == "true",
		"tribulation_on": raw_trib != "off" and raw_trib != "false",
		"policy": policy,
		"world_size": world_size,
		"max_turns": max_turns,
		"max_age": max_age,
		"verbose": args.has("--verbose"),
		"json": args.has("--json"),
		"tsv": args.has("--tsv"),
		"data_dir": _scalar_arg(args, "--data-dir", GameData.DEFAULT_DIR),
	}


## Validates `--origins` ids against frozen `character_attributes.json` origins (`gd.origins()`).
static func validate_origins(gd: GameData, p_origins: Array) -> Dictionary:
	var valid: PackedStringArray = PackedStringArray()
	for raw_def in gd.origins():
		if raw_def is Dictionary:
			var oid: String = str((raw_def as Dictionary).get("id", "")).strip_edges()
			if oid != "" and not valid.has(oid):
				valid.append(oid)
	var unknown: PackedStringArray = PackedStringArray()
	for raw_o in p_origins:
		var clean: String = str(raw_o).strip_edges()
		if clean == "" or not valid.has(clean):
			if not unknown.has(clean):
				unknown.append(clean)
	if not unknown.is_empty():
		return {
			"ok": false,
			"unknown": Array(unknown),
			"valid": Array(valid),
			"error": "Unknown origin(s): %s (valid origins: %s)" % [", ".join(unknown), ", ".join(valid)],
		}
	return {"ok": true, "unknown": [], "valid": Array(valid), "error": ""}


## Validates an optional `--dao <id>` flag against frozen `assets/data/dao.json`.
static func validate_dao_id(gd: GameData, p_dao_id: String) -> Dictionary:
	var clean: String = p_dao_id.strip_edges()
	if clean == "":
		return {"ok": true, "dao_id": "", "error": ""}
	if DaoWay.way(gd, clean).is_empty():
		return {
			"ok": false,
			"dao_id": clean,
			"error": "Unknown --dao id '%s' (not found in assets/data/dao.json; %d ways available)" % [clean, DaoWay.way_ids(gd).size()],
		}
	return {"ok": true, "dao_id": clean, "error": ""}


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
	var dao_id: String = ""
	var tribulation_on: bool = true
	var ratings_on: bool = false
	var policy: String = "competent"
	var world_size: int = 300
	var max_turns: int = MAX_TURNS
	var max_age: float = 0.0
	var _sim_us: int = 0
	var _turn_sheet: StatSheet = null
	var _turn_sheet_rev: int = -1
	var _turn_sheet_db_id: int = 0
	var _scan_gen: int = 0
	var _bl_ver: int = 0
	var _unreach_ver: int = 0
	var _market_places_db_id: int = 0
	var _market_places_ver: int = -1
	var _market_places: Array[String] = []
	var _tech_cache_db_id: int = 0
	var _tech_cache_season: int = -1
	var _tech_cache_loc: String = ""
	var _tech_cache_realm: int = -1
	var _tech_cache_want: int = -1
	var _tech_cache_sect: String = ""
	var _tech_cache_tech_cnt: int = -1
	var _tech_cache_known: int = -1
	var _tech_cache_bl_ver: int = -1
	var _tech_cache_unreach_ver: int = -1
	var _tech_cache_places_ver: int = -1
	var _tech_cache_gen: int = -1
	var _tech_cache_w: int = -1
	var _tech_cache_cap: int = -1
	var _tech_cache_best: Dictionary = {}
	var _tech_cache_best_p: float = -1.0
	var _tech_cache_best_place: String = ""
	var _auc_dirty_ver: int = 0
	var _auc_cache_db_id: int = 0
	var _auc_cache_season: int = -1
	var _auc_cache_loc: String = ""
	var _auc_cache_count: int = -1
	var _auc_cache_ver: int = -1
	var _auc_cache_open_here: Array[String] = []
	var _auc_cache_announced_soon: Array[String] = []


	func _init(p_gd: GameData, p_tree: DaoDoTree, cfg: Dictionary = {}) -> void:
		gd = p_gd
		tree = p_tree
		verbose = bool(cfg.get("verbose", false))
		edge_on = bool(cfg.get("edge_on", true))
		perk_id = str(cfg.get("perk_id", ""))
		dao_id = str(cfg.get("dao_id", "")).strip_edges()
		tribulation_on = bool(cfg.get("tribulation_on", true))
		ratings_on = bool(cfg.get("ratings_on", false))
		policy = str(cfg.get("policy", "competent"))
		world_size = int(cfg.get("world_size", 300))
		max_turns = maxi(1, int(cfg.get("max_turns", MAX_TURNS)))
		max_age = maxf(0.0, float(cfg.get("max_age", 0.0)))


	func _invalidate_sheet() -> void:
		_turn_sheet = null
		_turn_sheet_rev = -1
		_turn_sheet_db_id = 0


	func _invalidate_after_action(auc_dirty: bool = false, bl_dirty: bool = false, unreach_dirty: bool = false) -> void:
		_invalidate_sheet()
		_scan_gen += 1
		if auc_dirty:
			_auc_dirty_ver += 1
		if bl_dirty:
			_bl_ver += 1
		if unreach_dirty:
			_unreach_ver += 1


	func _clear_caches() -> void:
		_invalidate_sheet()
		_scan_gen = 0
		_bl_ver = 0
		_unreach_ver = 0
		_market_places_db_id = 0
		_market_places_ver = -1
		_market_places.clear()
		_tech_cache_db_id = 0
		_tech_cache_season = -1
		_tech_cache_loc = ""
		_tech_cache_realm = -1
		_tech_cache_want = -1
		_tech_cache_sect = ""
		_tech_cache_tech_cnt = -1
		_tech_cache_known = -1
		_tech_cache_bl_ver = -1
		_tech_cache_unreach_ver = -1
		_tech_cache_places_ver = -1
		_tech_cache_gen = -1
		_tech_cache_w = -1
		_tech_cache_cap = -1
		_tech_cache_best = {}
		_tech_cache_best_p = -1.0
		_tech_cache_best_place = ""
		_auc_dirty_ver = 0
		_auc_cache_db_id = 0
		_auc_cache_season = -1
		_auc_cache_loc = ""
		_auc_cache_count = -1
		_auc_cache_ver = -1
		_auc_cache_open_here.clear()
		_auc_cache_announced_soon.clear()


	func _sheet(s: GameSession) -> StatSheet:
		var db_id: int = s.db.get_instance_id() if s.db != null else 0
		if _turn_sheet != null and _turn_sheet_rev == s.state_revision and _turn_sheet_db_id == db_id:
			return _turn_sheet
		_turn_sheet = s.sheet()
		_turn_sheet_rev = s.state_revision
		_turn_sheet_db_id = db_id
		return _turn_sheet


	func _get_market_places(s: GameSession) -> Array[String]:
		var db_id: int = s.db.get_instance_id()
		var pver: int = s.db.places_version()
		if db_id == _market_places_db_id and pver == _market_places_ver:
			return _market_places
		_market_places.clear()
		for place in s.db.all("places"):
			if bool(place.get("market", false)):
				_market_places.append(str(place.id))
		_market_places_db_id = db_id
		_market_places_ver = pver
		return _market_places


	func _refresh_auction_cache(s: GameSession, c: Character) -> void:
		var db_id: int = s.db.get_instance_id()
		var s_now: int = s.season_index()
		var auc_cnt: int = s.db.count(MarketAuctions.TABLE)
		if (
			db_id == _auc_cache_db_id
			and s_now == _auc_cache_season
			and c.location_id == _auc_cache_loc
			and auc_cnt == _auc_cache_count
			and _auc_dirty_ver == _auc_cache_ver
		):
			return
		_auc_cache_open_here.clear()
		_auc_cache_announced_soon.clear()
		for raw_a in s.db.all(MarketAuctions.TABLE):
			if not (raw_a is Dictionary):
				continue
			var auc: Dictionary = raw_a as Dictionary
			var status: String = str(auc.get("status", ""))
			var aid: String = str(auc.get("id", ""))
			if aid == "":
				continue
			if status == "open":
				if str(auc.get("place_id", "")) == c.location_id:
					_auc_cache_open_here.append(aid)
			elif status == "announced":
				var lead_s: int = int(auc.get("fire_season", -1)) - s_now
				if lead_s >= 1 and lead_s <= 4:
					_auc_cache_announced_soon.append(aid)
		_auc_cache_db_id = db_id
		_auc_cache_season = s_now
		_auc_cache_loc = c.location_id
		_auc_cache_count = auc_cnt
		_auc_cache_ver = _auc_dirty_ver


	func _sim_cultivate(s: GameSession, seasons: int) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.cultivate(seasons)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_closed_door(s: GameSession, years: int) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.closed_door(years)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_explore(s: GameSession) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.explore()
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_mission(s: GameSession) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.mission()
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_travel(s: GameSession, dest: String) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.travel(dest)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_breakthrough(s: GameSession, use_pill: bool) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.breakthrough(use_pill)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_craft(s: GameSession, recipe_id: String) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.craft(recipe_id)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_buy(s: GameSession, item_id: String) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.buy(item_id)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_harvest(s: GameSession, plot: int) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.harvest(plot)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_plant(s: GameSession, arg: String) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.plant(arg)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_use_item(s: GameSession, item_id: String) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.use_item(item_id)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_choose(s: GameSession, idx: int) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.choose(idx)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action(true)
		return r


	func _sim_choose_mercy(s: GameSession, kill: bool) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.choose_mercy(kill)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action(true)
		return r


	func _sim_commit_perk(s: GameSession, pid: String) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.commit_perk(pid)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_way_pick_glimpse(s: GameSession, wid: String) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.way_pick_glimpse(wid)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_hatch_beast(s: GameSession, item_id: String) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.hatch_beast(item_id)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _sim_draw_talisman(s: GameSession, req: Dictionary) -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = s.draw_talisman(req)
		_sim_us += Time.get_ticks_usec() - t0
		_invalidate_after_action()
		return r


	func _build_seed_world(seed_v: int) -> WorldDB:
		var world_rng := RandomNumberGenerator.new()
		world_rng.seed = seed_v
		if gd.registry.has_file(WorldBuilder.HISTORY_FILE) and gd.registry.has_file(ContinentData.DATA_FILE):
			var builder := WorldBuilder.new(gd, tree)
			var wdb: WorldDB = builder.generate(world_rng, str(seed_v))
			if not builder.errors.is_empty():
				push_error("World build: %s" % "; ".join(builder.errors))
			return wdb
		var gen := WorldGenerator.new(gd, tree)
		return gen.generate(world_rng)


	## Runs all [param origins] for a single seed, sharing 1 generated [WorldDB] snapshot
	## across origins (cloning via [method WorldDB.to_dict]/[method WorldDB.from_dict]) to
	## eliminate redundant worldgens while keeping each life isolated and bit-identical.
	func run_seed(seed_v: int, origins: Array, elements: int) -> Array:
		var out: Array = []
		if origins.is_empty():
			return out
		if origins.size() == 1:
			out.append(run_life(seed_v, str(origins[0]), elements))
			return out
		var wg_t0: int = Time.get_ticks_usec()
		var base_db: WorldDB = _build_seed_world(seed_v)
		var snap: Dictionary = base_db.to_dict(false)
		var base_db_id: int = base_db.get_instance_id()
		GameSession.evict_db_caches(base_db_id)
		base_db = null
		var build_snap_us: int = Time.get_ticks_usec() - wg_t0
		for oi in origins.size():
			var origin: String = str(origins[oi])
			var is_last: bool = (oi == origins.size() - 1)
			var clone_t0: int = Time.get_ticks_usec()
			var origin_db: WorldDB = WorldDB.from_dict(snap, not is_last, true)
			if is_last:
				snap = {}
			var clone_us: int = Time.get_ticks_usec() - clone_t0
			var pre_wg_us: int = (build_snap_us if oi == 0 else 0) + clone_us
			if origin_db == null:
				push_error("WorldDB.from_dict failed for seed %d origin %s; falling back to fresh worldgen" % [seed_v, origin])
				out.append(run_life(seed_v, origin, elements))
			else:
				out.append(run_life(seed_v, origin, elements, origin_db, pre_wg_us))
				origin_db = null
		return out


	## Creates an empty per-life tracking state dictionary.
	static func make_state(seed_v: int, origin: String, root_desc: String = "", n_eff: float = 0.0) -> Dictionary:
		return {
			"seed": seed_v, "origin": origin, "root": root_desc, "elements": n_eff,
			"reached": {}, "arrived": {}, "tech_price": 0, "events": 0, "mercy_events": 0,
			"bt_attempts": 0, "crafts": 0, "trips": 0, "max_lt": 0, "target": "",
			"next_trip_year": 0, "pill_sources": [], "builds": 0, "refines": 0,
			"turn": 0, "use": {}, "odds": {}, "first_lines": {}, "unreachable": {},
			"perk_picks": 0, "way_glimpses": 0, "relocations": 0,
			"mastery_picks": 0, "way_nodes": 0, "talismans_drawn": 0,
			"gp_pledges": 0, "gp_pledged_lt": 0, "gp_accesses": 0,
			"auctions_entered": 0, "auction_bids": 0, "auction_wins": 0,
			"companions_bought": 0, "beasts_hatched": 0,
			"dao_requested": "", "dao_unlocked": false, "dao_nodes": 0, "ways_unlocked": [],
			"relocate_target": "", "next_relocate_year": 0, "next_gp_pledge_year": 0,
			"next_talisman_year": 0, "next_companion_buy_year": 0, "next_hatch_year": 0,
			"auctions_done": {}, "tech_blacklist": {},
			"auction_target_id": "", "auction_target_place": "", "next_auction_trip_year": 0,
			"spin_breaks": 0,
			"worldgen_s": 0.0, "sim_s": 0.0, "bot_logic_s": 0.0, "seasons": 0, "turns": 0,
		}


	## Runs one full player life and calls [method GameSession.shutdown] before returning.
	func run_life(seed_v: int, origin: String, elements: int, prebuilt_db: WorldDB = null, pre_worldgen_us: int = 0) -> Dictionary:
		_clear_caches()
		_sim_us = 0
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
		var wg_t0: int = Time.get_ticks_usec()
		if prebuilt_db != null:
			s.new_game_with_world(seed_v, spec, prebuilt_db)
		else:
			s.new_game(seed_v, spec)
		var worldgen_us: int = pre_worldgen_us + (Time.get_ticks_usec() - wg_t0)
		var st: Dictionary = make_state(seed_v, origin, s.player.linh_can.describe(gd), s.player.linh_can.n_eff(gd))
		var start_s_idx: int = s.season_index()
		var last_s_idx: int = start_s_idx
		var free_streak: int = 0
		var turns_run: int = 0
		var loop_t0: int = Time.get_ticks_usec()
		for turn in max_turns:
			if s.life_over or s.player.realm_index >= gd.realms().size() - 1:
				break
			if max_age > 0.0 and s.player.age >= max_age:
				break
			turns_run += 1
			var pre_s_idx: int = s.season_index()
			step(s, st)
			var post_s_idx: int = s.season_index()
			if post_s_idx == pre_s_idx and post_s_idx == last_s_idx:
				free_streak += 1
				if free_streak >= MAX_FREE_ACTIONS_PER_SEASON and not s.life_over \
						and s.pending_perk_offer.is_empty() and not s.has_pending_way_glimpse() \
						and not s.has_pending_mercy() and not s.has_pending_event():
					st["spin_breaks"] = int(st.get("spin_breaks", 0)) + 1
					st.target = ""
					st.use["cultivate"] = int(st.use.get("cultivate", 0)) + 1
					_sim_cultivate(s, 1)
					free_streak = 0
					last_s_idx = s.season_index()
			else:
				free_streak = 0
				last_s_idx = post_s_idx
			if verbose and turn % 80 == 0:
				var pl: Dictionary = plan(s)
				print("    năm %d tuổi %.0f %s LT %d Đan Đạo %d at %s | %s" % [
					s.year, s.player.age, gd.realm_label(s.player.realm_index, s.player.stage),
					s.player.linh_thach, s.player.skill_level(Alchemy.SKILL), s.player.location_id,
					"; ".join(pl.get("statuses", []).map(func(x): return x.text))
				])
			st.max_lt = maxi(int(st.max_lt), s.player.linh_thach)
		var loop_us: int = Time.get_ticks_usec() - loop_t0
		var sim_us: int = mini(_sim_us, loop_us)
		var bot_us: int = maxi(0, loop_us - sim_us)
		st["worldgen_s"] = snappedf(float(worldgen_us) / 1000000.0, 0.001)
		st["sim_s"] = snappedf(float(sim_us) / 1000000.0, 0.001)
		st["bot_logic_s"] = snappedf(float(bot_us) / 1000000.0, 0.001)
		st["seasons"] = s.season_index() - start_s_idx
		st["turns"] = turns_run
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
		st["dao_requested"] = dao_id
		st["ways_unlocked"] = c.ways_unlocked.duplicate()
		st["dao_unlocked"] = dao_id != "" and c.ways_unlocked.has(dao_id)
		st["dao_nodes"] = maxi(0, Array(c.way_nodes_open.get(dao_id, [])).size() - 1) if bool(st["dao_unlocked"]) else 0
		_clear_caches()
		s.shutdown()
		c = null
		s = null
		llm = null
		return st


	## Executes one autoplay decision turn (handling blocking modals, breakthrough, and policy actions).
	func step(s: GameSession, st: Dictionary) -> void:
		_invalidate_sheet()
		_step_inner(s, st)
		_invalidate_sheet()


	func _step_inner(s: GameSession, st: Dictionary) -> void:
		var c: Character = s.player
		if not s.pending_perk_offer.is_empty():
			st["perk_picks"] = int(st.get("perk_picks", 0)) + 1
			st.use["perk_pick"] = int(st.use.get("perk_pick", 0)) + 1
			var chosen_perk: String = _pick_best_perk(s)
			var pr: Dictionary = _sim_commit_perk(s, chosen_perk)
			if not bool(pr.get("ok", false)) and not s.pending_perk_offer.is_empty():
				for raw_p in s.pending_perk_offer:
					var pid: String = str(raw_p)
					if pid != chosen_perk and bool(_sim_commit_perk(s, pid).get("ok", false)):
						break
			return
		if s.has_pending_way_glimpse():
			st["way_glimpses"] = int(st.get("way_glimpses", 0)) + 1
			st.use["way_glimpse"] = int(st.use.get("way_glimpse", 0)) + 1
			var chosen_way: String = _pick_best_way(s)
			var wr: Dictionary = _sim_way_pick_glimpse(s, chosen_way)
			if not bool(wr.get("ok", false)) and s.has_pending_way_glimpse():
				var offer: Array = Array(s.pending_way_glimpse.get("offer", []))
				for raw_w in offer:
					var wid: String = str(raw_w)
					if wid != chosen_way and bool(_sim_way_pick_glimpse(s, wid).get("ok", false)):
						break
				if s.has_pending_way_glimpse():
					_sim_way_pick_glimpse(s, "")
			return
		if s.has_pending_mercy():
			st["mercy_events"] = int(st.get("mercy_events", 0)) + 1
			st.use["mercy"] = int(st.use.get("mercy", 0)) + 1
			var mr: Dictionary = _sim_choose_mercy(s, false)
			if not bool(mr.get("ok", false)) and s.has_pending_mercy():
				_sim_choose_mercy(s, true)
			return
		if s.has_pending_event():
			st.events = int(st.events) + 1
			var chosen: int = best_choice(s)
			var er: Dictionary = _sim_choose(s, chosen)
			if not bool(er.get("ok", false)) and s.has_pending_event():
				var choices: Array = Array(s.pending_event.get("choices", []))
				for i in choices.size():
					if i != chosen and bool(_sim_choose(s, i).get("ok", false)):
						break
			return
		if policy == "bare":
			_step_bare(s, st)
			return
		if breakthrough_if_ready(s, st):
			return
		_ensure_requested_dao(s, st)
		spend_points(s, st)
		var pl: Dictionary = {}
		var pl_rev: int = -1
		var tended_rev: int = -1
		if c.location_id == c.home_id:
			pl = plan(s)
			pl_rev = s.state_revision
			if tend_field(s, pl):
				return
			tended_rev = s.state_revision
		if maybe_technique(s, st):
			return
		st.turn = int(st.turn) + 1
		if int(st.turn) % 8 == 0:
			equip_idle(s)
		if str(st.target) != "":
			travel_step(s, st)
			return
		if pl_rev != s.state_revision:
			pl = plan(s)
			pl_rev = s.state_revision
		if maybe_relocate_home(s, st, pl):
			return
		if gather(s, st, pl):
			return
		if c.location_id == c.home_id:
			if tended_rev != s.state_revision and tend_field(s, pl):
				return
			at_market_shop(s, st, pl)
		elif not at_market_shop(s, st, pl) and not (bool(st.get("working", false)) and Advisor.can_work_here(s)) and not _waiting_for_auction_here(s, st):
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
				_sim_mission(s)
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
			var ex: Dictionary = _sim_explore(s)
			if not bool(ex.get("ok", false)):
				st.use["cultivate"] = int(st.use.get("cultivate", 0)) + 1
				_sim_cultivate(s, 1)
			return
		if policy == "ceiling" and c.location_id == c.home_id and not CultivationRules.at_bottleneck(c, gd):
			var sh: StatSheet = _sheet(s)
			var left: float = CultivationRules.lifespan(c, gd, sh).total - c.age
			if left > 5.0:
				var cd: Dictionary = _sim_closed_door(s, 1)
				if bool(cd.get("ok", false)):
					st.use["closed_door"] = int(st.use.get("closed_door", 0)) + 1
					return
		st.use["cultivate"] = int(st.use.get("cultivate", 0)) + 1
		_sim_cultivate(s, 1)


	func _step_bare(s: GameSession, st: Dictionary) -> void:
		var c: Character = s.player
		if CultivationRules.at_bottleneck(c, gd):
			if not st.arrived.has(c.realm_index):
				st.arrived[c.realm_index] = c.age
			if CultivationRules.bare_attempt_left(c, gd):
				_attempt_breakthrough(s, st, false)
				return
		st.use["cultivate"] = int(st.use.get("cultivate", 0)) + 1
		_sim_cultivate(s, 1)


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
			var r: Dictionary = _sim_explore(s)
			if not bool(r.get("ok", false)):
				st.use["cultivate"] = int(st.use.get("cultivate", 0)) + 1
				_sim_cultivate(s, 1)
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
			var sh: StatSheet = _sheet(s)
			for ing in recipe.ingredients:
				var stt: Dictionary = Advisor.ingredient_status(s, c, sh, ing)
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
		var sh: StatSheet = _sheet(s)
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
		var sh: StatSheet = _sheet(s)
		var pre_odds: float = compute_breakthrough_odds(s, c, gd, sh)
		st.bt_attempts = int(st.bt_attempts) + 1
		var out: Dictionary = _sim_breakthrough(s, true)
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
					var ex: Dictionary = _sim_explore(s)
					if not bool(ex.get("ok", false)):
						st.use["cultivate"] = int(st.use.get("cultivate", 0)) + 1
						_sim_cultivate(s, 1)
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


	## Buys a larger `storage` container (Trữ Vật Đại/Nang) at the current open market when cargo
	## weight exceeds 70% of capacity (or when [param force_for_weight] would overflow capacity).
	func _maybe_buy_storage_here(s: GameSession, reserve: int, force_for_weight: int = 0) -> bool:
		if s.market == null:
			return false
		var c: Character = s.player
		var place: Dictionary = s.db.get_record("places", c.location_id)
		if place.is_empty() or not bool(place.get("market", false)):
			return false
		if not bool(s.market.is_market_open_to_player(c.location_id, c.sect_id)):
			return false
		var cur_w: int = Market.cargo_weight(gd, s.db, c.id)
		var cur_cap: int = Market.cargo_capacity(gd, s.db, c.id)
		var need_more: bool = (force_for_weight > 0 and cur_w + force_for_weight > cur_cap) \
			or (cur_cap > 0 and float(cur_w) >= float(cur_cap) * 0.70)
		if not need_more:
			return false
		var sh: StatSheet = _sheet(s)
		var best_st: Dictionary = {}
		var best_cap: int = cur_cap
		var best_price: int = 1 << 30
		for it in s.market.stock(c.location_id):
			if str(it.get("kind", "")) != "storage":
				continue
			var cap_i: int = int(it.get("capacity", 0))
			if cap_i <= cur_cap:
				continue
			if force_for_weight > 0 and cap_i < cur_w + force_for_weight:
				continue
			var p: int = s.market.buy_price(c, sh, it, c.location_id)
			if p <= 0 or c.linh_thach - p < reserve:
				continue
			if cap_i > best_cap or (cap_i == best_cap and p < best_price):
				best_cap = cap_i
				best_price = p
				best_st = it
		if best_st.is_empty():
			return false
		return bool(_sim_buy(s, str(best_st.id)).get("ok", false))


	## Rule 18 in play: moves to a main method that reaches the next realm, restricting market scan
	## to known, unsealed, reachable, unembargoed places and non-forbidden, carryable manuals so
	## continent worlds never livelock (AC-BH-20).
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
				_invalidate_after_action()
				st.tech_price = 0
				return false
		_maybe_buy_storage_here(s, 0)
		var cur_w: int = Market.cargo_weight(gd, s.db, c.id)
		var cur_cap: int = Market.cargo_capacity(gd, s.db, c.id)
		var db_id: int = s.db.get_instance_id()
		var s_idx: int = s.season_index()
		var pver: int = s.db.places_version()
		var known_cnt: int = s.knowledge.places.size() if s.knowledge != null else -1
		var tech_cnt: int = c.techniques.size()
		var best: Dictionary = {}
		var best_p: float = -1.0
		var best_place: String = ""
		var cache_hit: bool = (
			db_id == _tech_cache_db_id
			and s_idx == _tech_cache_season
			and c.location_id == _tech_cache_loc
			and c.realm_index == _tech_cache_realm
			and want == _tech_cache_want
			and c.sect_id == _tech_cache_sect
			and tech_cnt == _tech_cache_tech_cnt
			and known_cnt == _tech_cache_known
			and _bl_ver == _tech_cache_bl_ver
			and _unreach_ver == _tech_cache_unreach_ver
			and pver == _tech_cache_places_ver
			and _scan_gen == _tech_cache_gen
			and cur_w == _tech_cache_w
			and cur_cap == _tech_cache_cap
		)
		if cache_hit:
			best = _tech_cache_best
			best_p = _tech_cache_best_p
			best_place = _tech_cache_best_place
		else:
			var bl: Dictionary = st.get("tech_blacklist", {})
			var bought_storage: bool = false
			for pid in _get_market_places(s):
				if pid != c.location_id and not _can_target_place(s, st, pid):
					continue
				if not s.market.is_market_open_to_player(pid, c.sect_id):
					continue
				for it in s.market.stock(pid):
					if it.kind != "cong_phap" or int(it.tier) < want or str(it.tech_kind) != "main" or not CongPhap.usable(c, it):
						continue
					if s.market.is_forbidden_manual_here(it, pid):
						continue
					var iid_s: String = str(it.get("id", ""))
					var bl_key: String = "%s|%s" % [pid, str(it.get("tech_id", ""))]
					if (iid_s != "" and s.year < int(bl.get(iid_s, -1))) or s.year < int(bl.get(bl_key, -1)):
						continue
					var add_w: int = Market.item_weight_unit(gd, it)
					if add_w > 0 and cur_w + add_w > cur_cap:
						if pid == c.location_id and _maybe_buy_storage_here(s, 0, add_w):
							cur_cap = Market.cargo_capacity(gd, s.db, c.id)
							bought_storage = true
						if cur_w + add_w > cur_cap:
							continue
					var p: float = CongPhap.avg_purity(c, it)
					if p > best_p:
						best_p = p
						best = it
						best_place = pid
			if not bought_storage:
				_tech_cache_db_id = db_id
				_tech_cache_season = s_idx
				_tech_cache_loc = c.location_id
				_tech_cache_realm = c.realm_index
				_tech_cache_want = want
				_tech_cache_sect = c.sect_id
				_tech_cache_tech_cnt = tech_cnt
				_tech_cache_known = known_cnt
				_tech_cache_bl_ver = _bl_ver
				_tech_cache_unreach_ver = _unreach_ver
				_tech_cache_places_ver = pver
				_tech_cache_gen = _scan_gen
				_tech_cache_w = cur_w
				_tech_cache_cap = cur_cap
				_tech_cache_best = best
				_tech_cache_best_p = best_p
				_tech_cache_best_place = best_place
		if best.is_empty() or best_p <= 0.0:
			st.tech_price = 0
			return false
		var price: int = s.market.buy_price(c, _sheet(s), best, best_place)
		st["tech_price"] = price
		if c.linh_thach < price:
			return false
		if c.location_id != best_place:
			st.target = best_place
			return true
		var br: Dictionary = _sim_buy(s, best.id)
		if bool(br.get("ok", false)):
			var mine: Array = s.db.items_of(c.id).filter(func(i): return i.kind == "cong_phap" and i.get("tech_id", "") == best.tech_id)
			if not mine.is_empty():
				s.learn(mine[0].id)
				s.set_slot("main", 0, str(best.tech_id))
				_invalidate_after_action()
			st.tech_price = 0
		else:
			var bl_w: Dictionary = st.get("tech_blacklist", {})
			var fail_until: int = s.year + 10
			var bid_s: String = str(best.get("id", ""))
			if bid_s != "":
				bl_w[bid_s] = fail_until
			bl_w["%s|%s" % [best_place, str(best.get("tech_id", ""))]] = fail_until
			st["tech_blacklist"] = bl_w
			_invalidate_after_action(false, true)
			st.tech_price = 0
		return false


	## Picks the highest-value offered Destiny Perk (honoring explicit [member perk_id] if offered).
	func _pick_best_perk(s: GameSession) -> String:
		var offers: Array = s.pending_perk_offer
		if offers.is_empty():
			return ""
		if perk_id != "" and offers.has(perk_id):
			return perk_id
		for pref in PERK_PRIORITY:
			if offers.has(pref):
				return pref
		var best_id: String = str(offers[0])
		var best_sc: float = -INF
		for raw_pid in offers:
			var pid: String = str(raw_pid)
			var pdef: Dictionary = ProgressionEdges.perk(gd, pid)
			var sc: float = 0.0
			for fx in pdef.get("effects", []):
				if fx is Dictionary:
					sc += float(TREE_WEIGHTS.get(str((fx as Dictionary).get("stat", "")), 0.5)) * float((fx as Dictionary).get("value", 0.0))
			if sc > best_sc:
				best_sc = sc
				best_id = pid
		return best_id


	## Picks a compatible offered Way for a pending Way Glimpse (or "" to decline at Way cap).
	## Honors explicit [member dao_id] whenever offered and not yet unlocked (AC-DAO-10).
	func _pick_best_way(s: GameSession) -> String:
		var c: Character = s.player
		if c.ways_unlocked.size() >= DaoWay.max_ways(c, gd):
			return ""
		var offer: Array = Array(s.pending_way_glimpse.get("offer", []))
		if offer.is_empty():
			return ""
		if dao_id != "" and offer.has(dao_id) and not c.ways_unlocked.has(dao_id) and not DaoWay.way(gd, dao_id).is_empty():
			return dao_id
		var best_wid: String = ""
		var best_sc: float = -INF
		for raw_wid in offer:
			var wid: String = str(raw_wid)
			if wid == "" or c.ways_unlocked.has(wid):
				continue
			var w: Dictionary = DaoWay.way(gd, wid)
			if w.is_empty():
				continue
			var sc: float = 100.0 if DaoWay.meets_requirement(c, gd, w) else 0.0
			sc += float(WAY_CATEGORY_WEIGHTS.get(str(w.get("category", "")), 4.0))
			var req_v: Variant = w.get("req", null)
			if req_v is Dictionary and c.linh_can != null:
				var els_v: Variant = (req_v as Dictionary).get("elements", null)
				if els_v is Dictionary:
					for ek in (els_v as Dictionary):
						sc += c.linh_can.purity(str(ek)) * 0.1
			if sc > best_sc:
				best_sc = sc
				best_wid = wid
		return best_wid


	## When `--dao <id>` is active (AC-DAO-10), steers the character's first open R1+ Way Glimpse
	## slot to unlock the requested Way cleanly through [method GameSession.way_pick_glimpse].
	## No-op when `dao_id` is empty, already unlocked, or the character has no open glimpse slot.
	func _ensure_requested_dao(s: GameSession, st: Dictionary) -> bool:
		if dao_id == "":
			return false
		var c: Character = s.player
		if c == null or c.ways_unlocked.has(dao_id):
			return false
		if s.has_pending_way_glimpse():
			return false
		if DaoWay.way(gd, dao_id).is_empty():
			return false
		var slot_key: String = DaoWay.glimpse_slot_key(c, gd)
		if slot_key == "":
			return false
		s.pending_way_glimpse = {
			"realm": c.realm_index,
			"slot_key": slot_key,
			"offer": [dao_id],
			"source_event": "autoplay_dao_cli",
		}
		var wr: Dictionary = _sim_way_pick_glimpse(s, dao_id)
		if bool(wr.get("ok", false)):
			if not st.is_empty():
				st["way_glimpses"] = int(st.get("way_glimpses", 0)) + 1
				st.use["way_glimpse"] = int(st.use.get("way_glimpse", 0)) + 1
			return true
		s.pending_way_glimpse = {}
		return false


	func spend_points(s: GameSession, st: Dictionary = {}) -> void:
		var c: Character = s.player
		_spend_way_points(s, st)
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
				break
			_invalidate_after_action()
		_spend_mastery_points(s, st)


	## Allocates available Đạo Đồ Cluster Mastery points on unlocked non-keystone clusters.
	func _spend_mastery_points(s: GameSession, st: Dictionary) -> void:
		var c: Character = s.player
		var unspent: int = DaoDoMastery.points_unspent(c, gd)
		if unspent <= 0:
			return
		var unlocked: Array[int] = DaoDoMastery.unlocked_clusters(c, tree)
		if unlocked.is_empty():
			return
		var taken: Dictionary = DaoDoMastery.taken_mastery_ids(c)
		var picks: Array = []
		var sim_masteries: Dictionary = c.dao_do_masteries.duplicate(true)
		for cid in unlocked:
			if picks.size() >= unspent:
				break
			var ckey: String = str(cid)
			if sim_masteries.has(ckey):
				continue
			var gid: String = DaoDoMastery.cluster_group(tree, cid)
			if gid == "":
				continue
			var opts: Array = DaoDoMastery.group_options(gd, gid)
			var best_mid: String = ""
			var best_sc: float = -INF
			for raw_opt in opts:
				if not (raw_opt is Dictionary):
					continue
				var opt: Dictionary = raw_opt as Dictionary
				var mid: String = str(opt.get("id", ""))
				if mid == "" or taken.has(mid):
					continue
				if not bool(DaoDoMastery.can_allocate(c, gd, tree, cid, mid, sim_masteries).get("ok", false)):
					continue
				var sc: float = 0.0
				for m in opt.get("mods", []):
					if m is Dictionary:
						sc += float(TREE_WEIGHTS.get(str((m as Dictionary).get("stat", "")), 0.3)) * float((m as Dictionary).get("value", 0.0))
				if sc > best_sc:
					best_sc = sc
					best_mid = mid
			if best_mid != "":
				picks.append({"cluster_id": cid, "mastery_id": best_mid})
				taken[best_mid] = cid
				sim_masteries[ckey] = best_mid
		if picks.is_empty():
			return
		var mr: Dictionary = s.tree_mastery_apply(picks)
		if bool(mr.get("ok", false)):
			_invalidate_after_action()
			var n_applied: int = Array(mr.get("applied", [])).size()
			if not st.is_empty():
				st["mastery_picks"] = int(st.get("mastery_picks", 0)) + n_applied
				st.use["mastery"] = int(st.use.get("mastery", 0)) + n_applied


	## Spends shared skill points on unlocked Ways when affordable without starving the main tree.
	func _spend_way_points(s: GameSession, st: Dictionary) -> void:
		var c: Character = s.player
		if c.ways_unlocked.is_empty():
			return
		var cost: int = DaoWay.node_cost(gd)
		if cost <= 0 or c.tree_points < cost:
			return
		var total_way_nodes: int = 0
		for raw_wid in c.ways_unlocked:
			var wid_s: String = str(raw_wid)
			total_way_nodes += maxi(0, Array(c.way_nodes_open.get(wid_s, [])).size() - 1)
		var target_way_nodes: int = maxi(2, c.tree_nodes.size() / 3)
		if total_way_nodes >= target_way_nodes:
			return
		var best_wid: String = ""
		var best_nid: int = -1
		var best_sc: float = -INF
		for raw_wid in c.ways_unlocked:
			var wid: String = str(raw_wid)
			var w: Dictionary = DaoWay.way(gd, wid)
			if w.is_empty():
				continue
			var open_arr: Array = Array(c.way_nodes_open.get(wid, []))
			if open_arr.is_empty():
				open_arr = [int(w.get("start_id", 0))]
			var open_set: Dictionary = {}
			for ox in open_arr:
				open_set[int(ox)] = true
			var seen_cand: Dictionary = {}
			for ox in open_arr:
				for nb in DaoWay.neighbors(gd, wid, int(ox)):
					var nbi: int = int(nb)
					if open_set.has(nbi) or seen_cand.has(nbi):
						continue
					seen_cand[nbi] = true
					if not bool(DaoWay.validate_allocations(c, gd, wid, [nbi]).get("ok", false)):
						continue
					var nd: Dictionary = DaoWay.node(gd, wid, nbi)
					var sc: float = 0.0
					for m in nd.get("mods", []):
						if m is Dictionary:
							sc += float(TREE_WEIGHTS.get(str((m as Dictionary).get("stat", "")), 0.25)) * float((m as Dictionary).get("value", 0.0))
					var kind: String = str(nd.get("kind", ""))
					if kind == "capstone":
						sc += 10.0
					elif kind == "notable":
						sc += 3.0
					if dao_id != "" and wid == dao_id:
						sc += 50.0
					if sc > best_sc:
						best_sc = sc
						best_wid = wid
						best_nid = nbi
		if best_wid != "" and best_nid >= 0:
			var wr: Dictionary = s.way_apply(best_wid, [best_nid])
			if bool(wr.get("ok", false)):
				_invalidate_after_action()
				if not st.is_empty():
					st["way_nodes"] = int(st.get("way_nodes", 0)) + 1
					st.use["way_node"] = int(st.use.get("way_node", 0)) + 1


	func node_value(nid: int, c: Character) -> float:
		var nd: Dictionary = tree.node(nid)
		var scale: float = tree.node_scale(nid, c.linh_can, gd)
		var v: float = 0.0
		for m in nd.get("mods", []):
			v += float(TREE_WEIGHTS.get(str(m.stat), 0.2)) * float(m.value) * scale
		return v


	## True when the player's Đan Đạo level is still below the current breakthrough recipe's min_level.
	func _needs_alchemy_training(s: GameSession, pl: Dictionary) -> bool:
		var recipe: Dictionary = pl.get("recipe", {})
		if recipe.is_empty() or not pl.get("pill", {}).is_empty():
			return false
		return s.player.skill_level(Alchemy.SKILL) < int(recipe.get("min_level", 1))


	## Returns true when [param herb_id] is in the realm seed catalog and plantable at the player's home.
	func _can_plant_seed_here(s: GameSession, herb_id: String) -> bool:
		if herb_id == "":
			return false
		var t: Dictionary = gd.herb(herb_id)
		if t.is_empty():
			return false
		if not ItemFactory.is_basic_herb(t) and not s.field.is_seed_allowed_at_realm(herb_id, s.player.realm_index):
			return false
		var home: Dictionary = s.db.get_record("places", s.player.home_id)
		var hf: Dictionary = HerbFit.fit(gd, t, home, s.db)
		return bool(hf.get("plantable", false))


	## Collects unique herb template IDs whose HerbFit matters for the active breakthrough plan
	## (plus `ngung_khi_thao` while Đan Đạo < recipe.min_level).
	func _plan_fit_herbs(s: GameSession, pl: Dictionary) -> Array[String]:
		var out: Array[String] = []
		var seen: Dictionary = {}
		for stt in pl.get("statuses", []):
			var hid: String = str(stt.get("herb", ""))
			if hid != "" and not seen.has(hid) and not gd.herb(hid).is_empty():
				seen[hid] = true
				out.append(hid)
		if _needs_alchemy_training(s, pl) and not seen.has("ngung_khi_thao") and not gd.herb("ngung_khi_thao").is_empty():
			seen["ngung_khi_thao"] = true
			out.append("ngung_khi_thao")
		return out


	## Evaluates `{plantable_count, min_fit, sum_fit, needs_relocate}` across [param herbs] at [param place].
	func _place_herb_fit_summary(s: GameSession, place: Dictionary, herbs: Array[String]) -> Dictionary:
		var plantable_count: int = 0
		var min_fit: float = 1.0
		var sum_fit: float = 0.0
		var needs_relocate: bool = false
		for hid in herbs:
			var hf: Dictionary = HerbFit.fit(gd, gd.herb(hid), place, s.db)
			var raw_fit: float = float(hf.get("fit", -1.0))
			var eff_fit: float = 1.0 if raw_fit < 0.0 else raw_fit
			var ok_p: bool = bool(hf.get("plantable", true))
			if ok_p:
				plantable_count += 1
			else:
				needs_relocate = true
			if raw_fit >= 0.0 and raw_fit < HERB_FIT_RELOCATE_MIN:
				needs_relocate = true
			min_fit = minf(min_fit, eff_fit)
			sum_fit += eff_fit
		return {
			"plantable_count": plantable_count,
			"min_fit": min_fit,
			"sum_fit": sum_fit,
			"needs_relocate": needs_relocate,
		}


	## True when any planted explicit breakthrough main herb for the current realm plan is already
	## past [param min_frac] of its required [code]min_age[/code], guarding against abandoning grown crops.
	func _has_progressed_breakthrough_herb(s: GameSession, pl: Dictionary, min_frac: float = 0.25) -> bool:
		if pl.is_empty() or pl.get("recipe", {}).is_empty():
			return false
		var need_ages: Dictionary = {}
		for ing in pl.get("recipe", {}).get("ingredients", []):
			if Alchemy.is_herb_entry(ing):
				var hid: String = str(ing.herb)
				need_ages[hid] = maxf(float(need_ages.get(hid, 0.0)), maxf(1.0, float(ing.get("min_age", 1.0))))
		if need_ages.is_empty():
			return false
		for h in s.field.planted(s.player).values():
			var tpl: String = str(h.get("template", ""))
			if need_ages.has(tpl) and float(h.get("age", 0.0)) > float(need_ages[tpl]) * min_frac:
				return true
		return false


	## Relocates the player's home residence when any plan herb (or `ngung_khi_thao` while Đan Đạo
	## < recipe.min_level) has HerbFit < 0.45 or is unplantable at `c.home_id`. Travels to the
	## nearest known settled place maximizing plan HerbFit with an affordable grade-1 residence
	## and calls `s.take_residence(1, false)`. Never soft-locks when none better or unaffordable,
	## and never relocates while a current-plan breakthrough herb is > 25% grown.
	func maybe_relocate_home(s: GameSession, st: Dictionary, pl: Dictionary) -> bool:
		var c: Character = s.player
		if _has_progressed_breakthrough_herb(s, pl, 0.25):
			if str(st.get("relocate_target", "")) != "":
				st["relocate_target"] = ""
			return false
		var pending_dest: String = str(st.get("relocate_target", ""))
		if pending_dest != "":
			if c.location_id == pending_dest:
				st["relocate_target"] = ""
				var tr: Dictionary = s.take_residence(1, false)
				_invalidate_after_action()
				if bool(tr.get("ok", false)):
					st["relocations"] = int(st.get("relocations", 0)) + 1
					st.use["relocate"] = int(st.use.get("relocate", 0)) + 1
					st["next_relocate_year"] = s.year + 5
					return true
				st["next_relocate_year"] = s.year + 3
				return false
			if _can_target_place(s, st, pending_dest):
				st.target = pending_dest
				return true
			st["relocate_target"] = ""
			st["next_relocate_year"] = s.year + 3
			return false
		if pl.is_empty() or pl.get("recipe", {}).is_empty() or not pl.get("pill", {}).is_empty():
			return false
		if s.year < int(st.get("next_relocate_year", 0)):
			return false
		var want_herbs: Array[String] = _plan_fit_herbs(s, pl)
		if want_herbs.is_empty():
			return false
		var home: Dictionary = s.db.get_record("places", c.home_id)
		if home.is_empty() or home.get("qi", {}).is_empty():
			return false
		var home_eval: Dictionary = _place_herb_fit_summary(s, home, want_herbs)
		if not bool(home_eval.needs_relocate):
			return false
		var mcfg: Dictionary = MapWorks.cfg(gd)
		if c.realm_index < int(mcfg.get("grade_realm_min", {}).get("1", 0)):
			return false
		var furnish_g1: float = float(mcfg.get("furnish_per_grade", 0.05))
		var at: Dictionary = s.db.get_record("places", c.location_id)
		var at_tile_v: Variant = at.get("tile", null)
		var has_at_tile: bool = (at_tile_v is Vector2i) or (at_tile_v is Array and (at_tile_v as Array).size() >= 2)
		var at_tile: Vector2i = GameSession._vec2i_from_tile(at_tile_v) if has_at_tile else Vector2i.ZERO
		var cand_ids: Array = s.knowledge.places.keys() if s.knowledge != null else s.db.all("places").map(func(x): return str(x.id))
		var best_pid: String = ""
		var best_plantable: int = -1
		var best_meets_min: bool = false
		var best_score: float = -INF
		for raw_pid in cand_ids:
			var pid: String = str(raw_pid)
			if pid == "" or pid == c.home_id:
				continue
			if pid != c.location_id and not _can_target_place(s, st, pid):
				continue
			var p: Dictionary = s.db.get_record("places", pid)
			if p.is_empty() or p.get("qi", {}).is_empty() or not MapWorks.settled(gd, p):
				continue
			if bool(p.get("destroyed", false)) or bool(p.get("closed", false)):
				continue
			if c.sect_id != "" and str(p.get("sect_id", "")) == c.sect_id:
				continue
			if CaveAbode.effective_max_grade(gd, s.db, p) < 1:
				continue
			var d_res: float = float(LandQi.stacked_density(gd, c, p.qi, float(p.density), 0.0, 0.0, 0.0, s.db, pid).total) + furnish_g1
			var rent: int = MapWorks.rent(gd, c.realm_index, d_res)
			var min_budget: int = maxi(rent * 4, rent + 10) if rent > 0 else 0
			if c.linh_thach < min_budget:
				continue
			var ev: Dictionary = _place_herb_fit_summary(s, p, want_herbs)
			var p_cnt: int = int(ev.plantable_count)
			var m_fit: float = float(ev.min_fit)
			var h_cnt: int = int(home_eval.plantable_count)
			var h_fit: float = float(home_eval.min_fit)
			var improves: bool = (p_cnt > h_cnt) or (p_cnt == h_cnt and m_fit >= h_fit + 0.10)
			if not improves:
				continue
			var dist: float = 0.0
			if has_at_tile:
				var p_tile_v: Variant = p.get("tile", null)
				if (p_tile_v is Vector2i) or (p_tile_v is Array and (p_tile_v as Array).size() >= 2):
					var p_tile: Vector2i = GameSession._vec2i_from_tile(p_tile_v)
					dist = float(maxi(absi(p_tile.x - at_tile.x), absi(p_tile.y - at_tile.y)))
			var meets_min: bool = m_fit >= HERB_FIT_RELOCATE_MIN
			var avg_fit: float = float(ev.sum_fit) / maxf(1.0, float(want_herbs.size()))
			var sc: float = m_fit + 0.30 * avg_fit - 0.004 * dist
			var better: bool = false
			if best_pid == "":
				better = true
			elif p_cnt != best_plantable:
				better = p_cnt > best_plantable
			elif meets_min != best_meets_min:
				better = meets_min
			else:
				better = sc > best_score
			if better:
				best_pid = pid
				best_plantable = p_cnt
				best_meets_min = meets_min
				best_score = sc
		if best_pid == "":
			st["next_relocate_year"] = s.year + 5
			return false
		if c.location_id == best_pid:
			var tr2: Dictionary = s.take_residence(1, false)
			_invalidate_after_action()
			if bool(tr2.get("ok", false)):
				st["relocations"] = int(st.get("relocations", 0)) + 1
				st.use["relocate"] = int(st.use.get("relocate", 0)) + 1
				st["next_relocate_year"] = s.year + 5
				return true
			st["next_relocate_year"] = s.year + 3
			return false
		st["relocate_target"] = best_pid
		st.target = best_pid
		return true


	## Plants, harvests and transplants for the breakthrough plan; fills spare plots with
	## cheap herbs for Đan Đạo training. Skips unplantable herbs instead of breaking early.
	## Returns true when it did something (free actions).
	func tend_field(s: GameSession, pl: Dictionary) -> bool:
		var c: Character = s.player
		var acted: bool = false
		var plan_herbs: Array = pl.get("statuses", []).map(func(x): return x.herb)
		for p in s.field.planted(c).keys():
			var h: Dictionary = s.field.planted(c)[p]
			if not plan_herbs.has(h.template) and float(h.age) >= float(gd.herb(h.template).mature_years):
				acted = _sim_harvest(s, int(p)).ok or acted
		var stt_pl: Dictionary = plan(s) if acted else pl
		for stt in stt_pl.get("statuses", []):
			var cmd: String = str(stt.command)
			if cmd.begins_with("harvest "):
				acted = _sim_harvest(s, int(cmd.get_slice(" ", 1))).ok or acted
			elif cmd.begins_with("plant "):
				var arg: String = cmd.get_slice(" ", 1)
				var is_item: bool = s.db.has_record("items", arg)
				if is_item or c.linh_thach >= int(gd.herb(stt.herb).seed_price):
					acted = _sim_plant(s, arg).ok or acted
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
				acted = _sim_harvest(s, int(p)).ok or acted
		var recipe: Dictionary = pl.get("recipe", {})
		if recipe.is_empty():
			return acted
		var sh: StatSheet = _sheet(s)
		# When all plots are full and the current breakthrough plan still lacks a higher-tier main herb
		# (e.g., anh_tam_lien at R2), uproot the lowest-progress obsolete crop to free plots cleanly.
		if s.field.free_plot(c, sh) == -1 and pl.get("pill", {}).is_empty():
			acted = _reclaim_obsolete_plots(s, c, sh, pl, recipe, plan_herbs) or acted
		var skip_herbs: Dictionary = {}
		var max_fills: int = maxi(1, s.field.plot_count(c, sh))
		for _fill_i in max_fills:
			if s.field.free_plot(c, sh) == -1:
				break
			var planted_one: bool = false
			var need_train: bool = c.skill_level(Alchemy.SKILL) < int(recipe.get("min_level", 1)) + 1
			var cands: Array[String] = []
			if need_train and Advisor.next_plant(s, recipe, 1) == "":
				var ng_planted: int = s.field.planted(c).values().filter(func(h): return h.template == "ngung_khi_thao").size()
				if ng_planted < 2:
					cands.append("ngung_khi_thao")
			var adv_next: String = Advisor.next_plant(s, recipe, CFG_RECIPES)
			if adv_next != "" and not cands.has(adv_next):
				cands.append(adv_next)
			for ing in recipe.get("ingredients", []):
				var hid: String = str(ing.herb) if Alchemy.is_herb_entry(ing) else Alchemy.basic_herb(gd, str(ing.element))
				if hid != "" and not cands.has(hid):
					var owned_cnt: int = s.db.items_of(c.id).filter(func(i): return i.kind == "herb" and i.template == hid).size()
					if owned_cnt < CFG_RECIPES * 2:
						cands.append(hid)
			if need_train:
				for train_h in ["ngung_khi_thao", "thanh_tam_lien"]:
					if not cands.has(train_h):
						cands.append(train_h)
			for cand in cands:
				if skip_herbs.has(cand):
					continue
				if not _can_plant_seed_here(s, cand):
					skip_herbs[cand] = true
					continue
				if c.linh_thach < int(gd.herb(cand).get("seed_price", 0)):
					skip_herbs[cand] = true
					continue
				if _sim_plant(s, cand).ok:
					acted = true
					planted_one = true
					break
				skip_herbs[cand] = true
			if not planted_one:
				break
		return acted


	## Uproots lowest-progress obsolete immature crops when all active plots are occupied and an
	## explicit current-realm breakthrough herb (or missing plan herb) is plantable/affordable now.
	func _reclaim_obsolete_plots(s: GameSession, c: Character, sh: StatSheet, _pl: Dictionary, recipe: Dictionary, plan_herbs: Array) -> bool:
		var total_plots: int = s.field.plot_count(c, sh)
		if total_plots <= 0:
			return false
		var main_reqs: Array = []
		var main_set: Dictionary = {}
		for ing in recipe.get("ingredients", []):
			if Alchemy.is_herb_entry(ing):
				var hid: String = str(ing.herb)
				main_set[hid] = true
				main_reqs.append({
					"herb": hid,
					"min_age": float(ing.get("min_age", 1.0)),
					"qty": maxi(1, int(ing.get("qty", 1))),
				})
		var acted: bool = false
		for req in main_reqs:
			var mhid: String = str(req.herb)
			var min_age: float = float(req.min_age)
			var qty: int = int(req.qty)
			for _slot_i in total_plots:
				var planted_map: Dictionary = s.field.planted(c)
				if s.field.free_plot(c, sh) != -1:
					break
				var ripe_held: int = 0
				var best_young_id: String = ""
				var best_young_age: float = -1.0
				for it in s.db.items_of(c.id):
					if str(it.get("kind", "")) != "herb" or int(it.get("plot", -1)) >= 0 or str(it.get("template", "")) != mhid:
						continue
					var a_v: float = float(it.get("age", 0.0))
					if a_v >= min_age - 1e-9:
						ripe_held += 1
					elif a_v > best_young_age:
						best_young_age = a_v
						best_young_id = str(it.id)
				var planted_cnt: int = 0
				for p_idx in planted_map.keys():
					if int(p_idx) >= 0 and int(p_idx) < total_plots and str(planted_map[p_idx].get("template", "")) == mhid:
						planted_cnt += 1
				if ripe_held + planted_cnt >= qty:
					break
				var can_plant_now: bool = (best_young_id != "") or (
					_can_plant_seed_here(s, mhid) and c.linh_thach >= int(gd.herb(mhid).get("seed_price", 0))
				)
				if not can_plant_now:
					break
				# Tier 1: non-plan obsolete herbs; Tier 2: non-main companion herbs if main herb has room needed.
				var victim_t1: int = -1
				var victim_t1_prog: float = INF
				var victim_t2: int = -1
				var victim_t2_prog: float = INF
				var want_main_plots: int = maxi(1, mini(qty - ripe_held, maxi(1, total_plots - 1)))
				for p_idx in planted_map.keys():
					var pi: int = int(p_idx)
					if pi < 0 or pi >= total_plots:
						continue
					var h: Dictionary = planted_map[p_idx]
					var tpl: String = str(h.get("template", ""))
					if main_set.has(tpl):
						continue
					var mat: float = maxf(1.0, float(gd.herb(tpl).get("mature_years", 1.0)))
					var prog: float = float(h.get("age", 0.0)) / mat
					if not plan_herbs.has(tpl):
						if prog < victim_t1_prog:
							victim_t1_prog = prog
							victim_t1 = pi
					elif planted_cnt < want_main_plots:
						if prog < victim_t2_prog:
							victim_t2_prog = prog
							victim_t2 = pi
				var victim: int = victim_t1 if victim_t1 != -1 else victim_t2
				if victim == -1:
					break
				if not bool(_sim_harvest(s, victim).get("ok", false)):
					break
				var plant_arg: String = best_young_id if best_young_id != "" else mhid
				var pr: Dictionary = _sim_plant(s, plant_arg)
				if bool(pr.get("ok", false)):
					acted = true
				else:
					break
		return acted


	func craft(s: GameSession, st: Dictionary, pl: Dictionary) -> bool:
		var c: Character = s.player
		var recipe: Dictionary = pl.get("recipe", {})
		if not recipe.is_empty():
			if s.alchemy.find_ingredients(c, recipe).ok and c.skill_level(Alchemy.SKILL) + 1 >= int(recipe.min_level) and c.linh_thach >= s.alchemy.fuel(recipe, c):
				if _sim_craft(s, recipe.id).ok:
					st.crafts = int(st.crafts) + 1
					return true
		var want: int = int(recipe.get("min_level", 1)) + 1
		st.use["crafttry"] = int(st.use.get("crafttry", 0)) + 1
		if c.skill_level(Alchemy.SKILL) >= want:
			return false
		for rid in ["hoang_long_dan", "tu_khi_dan", "thanh_doc_dan"]:
			var r: Dictionary = gd.recipe(rid)
			if r.is_empty():
				continue
			if c.skill_level(Alchemy.SKILL) + 1 >= int(r.min_level) and s.alchemy.find_ingredients(c, r).ok and not reserved(pl, r) and c.linh_thach >= s.alchemy.fuel(r, c):
				if _sim_craft(s, rid).ok:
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
		_invest_great_projects(s, st, reserve)
		_invest_auctions(s, st, reserve, pl)
		_invest_buy_starter_companion(s, st, reserve)
		if _invest_hatch_beast(s, st, reserve):
			return true
		if c.location_id == c.home_id and home_up(s, reserve):
			st.builds = int(st.builds) + 1
			return true
		if c.location_id == c.home_id:
			for fid in ["thanh_moc", "tu_linh", "ho_son"]:
				var ck: Dictionary = s.formations.can_build(c, fid)
				if ck.ok and c.linh_thach - int(ck.cost.lt) >= reserve + int(ck.cost.lt) / 2:
					st.builds = int(st.builds) + 1
					s.formation_build(fid)
					_invalidate_after_action()
					return true
		if _invest_draw_talisman(s, st, reserve):
			return true
		var base: String = "phi_kiem"
		var rk: Dictionary = s.refinery.check(c, base, c.realm_index)
		if rk.ok and c.linh_thach - int(rk.fuel) >= reserve * 2:
			st.refines = int(st.refines) + 1
			s.refine(base, c.realm_index)
			_invalidate_after_action()
			return true
		return false


	## Lightweight Great Projects hook (0-season): enables affordable active-perk access passes
	## at the current place/home and pledges surplus LT into funding Great Projects in-province.
	func _invest_great_projects(s: GameSession, st: Dictionary, reserve: int) -> void:
		if s.db == null or s.db.count(GreatProjects.TABLE) <= 0:
			return
		var c: Character = s.player
		var check_places: Array[String] = [c.location_id]
		if c.home_id != "" and c.home_id != c.location_id:
			check_places.append(c.home_id)
		for pid in check_places:
			if pid == "" or c.gp_access_toggles.has(pid):
				continue
			var rec: Dictionary = GreatProjects.place_record(s.db, pid)
			if rec.is_empty():
				continue
			var chk: Dictionary = GreatProjects.access_check(gd, s.db, c, pid)
			if not bool(chk.get("ok", false)) or str(chk.get("access_tier", "")) == "passive":
				continue
			var fee: int = int(chk.get("fee", 0))
			if fee > 0 and c.linh_thach - fee < reserve + fee * 4:
				continue
			var tr: Dictionary = s.toggle_great_project_access(pid, true)
			_invalidate_after_action()
			if bool(tr.get("ok", false)):
				st["gp_accesses"] = int(st.get("gp_accesses", 0)) + 1
				st.use["gp_access"] = int(st.use.get("gp_access", 0)) + 1
		if s.year < int(st.get("next_gp_pledge_year", 0)):
			return
		var cur_place: Dictionary = s.db.get_record("places", c.location_id)
		var prov_id: String = str(cur_place.get("province_id", ""))
		if prov_id == "":
			return
		var min_pledge_cfg: int = int(GreatProjects.constants(gd).get("min_pledge", 100))
		for raw_rec in GreatProjects.province_records(s.db, prov_id):
			if not (raw_rec is Dictionary):
				continue
			var rec: Dictionary = raw_rec as Dictionary
			if str(rec.get("work_phase", "")) != GreatProjects.PHASE_FUNDING:
				continue
			var rem_lt: int = maxi(0, int(rec.get("target_cost", 0)) - int(rec.get("pool_lt", 0)))
			if rem_lt <= 0:
				continue
			var min_p: int = mini(rem_lt, min_pledge_cfg)
			var surplus: int = c.linh_thach - reserve * 2
			if surplus < min_p:
				continue
			var amt: int = mini(rem_lt, maxi(min_p, mini(500, surplus / 4)))
			if amt < min_p or c.linh_thach - amt < reserve * 2:
				continue
			var pr: Dictionary = s.pledge_great_project(str(rec.get("place_id", "")), amt)
			_invalidate_after_action()
			if bool(pr.get("ok", false)):
				st["gp_pledges"] = int(st.get("gp_pledges", 0)) + 1
				st["gp_pledged_lt"] = int(st.get("gp_pledged_lt", 0)) + amt
				st.use["gp_pledge"] = int(st.use.get("gp_pledge", 0)) + 1
				st["next_gp_pledge_year"] = s.year + 4
				return
			st["next_gp_pledge_year"] = s.year + 2
			return


	## True when the bot has traveled to an announced auction's venue and is waiting for it to open
	## (or enter on this turn) so the home-return check does not pull it away early.
	func _waiting_for_auction_here(s: GameSession, st: Dictionary) -> bool:
		var aid: String = str(st.get("auction_target_id", ""))
		if aid == "":
			return false
		var c: Character = s.player
		var done_map: Dictionary = st.get("auctions_done", {})
		if done_map.has(aid) or str(st.get("auction_target_place", "")) != c.location_id:
			st["auction_target_id"] = ""
			st["auction_target_place"] = ""
			return false
		var auc: Dictionary = s.db.get_record(MarketAuctions.TABLE, aid)
		if auc.is_empty():
			st["auction_target_id"] = ""
			st["auction_target_place"] = ""
			return false
		var status: String = str(auc.get("status", ""))
		if status == "open":
			return true
		var lead_s: int = int(auc.get("fire_season", -1)) - s.season_index()
		if status == "announced" and lead_s >= 0 and lead_s <= 4:
			return true
		st["auction_target_id"] = ""
		st["auction_target_place"] = ""
		return false


	## Lightweight Great-Seat/City Auction hook: enters an open auction at the current settlement
	## when holding surplus LT, bids conservatively on relevant lots, then leaves cleanly.
	## When holding >= 2,000 LT surplus, also travels to nearby `"announced"` auctions carrying a
	## needed breakthrough pill/herb or relevant high-tier lot.
	func _invest_auctions(s: GameSession, st: Dictionary, reserve: int, pl: Dictionary = {}) -> void:
		if s.db == null or s.db.count(MarketAuctions.TABLE) <= 0:
			return
		var c: Character = s.player
		if c.linh_thach <= reserve + 50:
			return
		var done_map: Dictionary = st.get("auctions_done", {})
		_refresh_auction_cache(s, c)
		for aid in _auc_cache_open_here:
			if done_map.has(aid):
				continue
			done_map[aid] = true
			st["auctions_done"] = done_map
			_auc_dirty_ver += 1
			if str(st.get("auction_target_id", "")) == aid:
				st["auction_target_id"] = ""
				st["auction_target_place"] = ""
			var er: Dictionary = s.auction_enter(aid)
			_invalidate_after_action(true)
			if not bool(er.get("ok", false)):
				return
			st["auctions_entered"] = int(st.get("auctions_entered", 0)) + 1
			st.use["auction_enter"] = int(st.use.get("auction_enter", 0)) + 1
			for _step_i in 24:
				var cur_auc: Dictionary = s.db.get_record(MarketAuctions.TABLE, aid)
				if cur_auc.is_empty() or str(cur_auc.get("status", "")) != "open":
					break
				var ls: Dictionary = cur_auc.get("live_state", {}) as Dictionary if cur_auc.get("live_state", null) is Dictionary else {}
				if not bool(ls.get("active", false)):
					break
				var lots: Array = cur_auc.get("lots", []) as Array if cur_auc.get("lots", null) is Array else []
				var lidx: int = int(ls.get("lot_idx", 0))
				if lidx < 0 or lidx >= lots.size():
					break
				var lot: Dictionary = lots[lidx] as Dictionary
				if str(lot.get("status", "pending")) != "pending":
					break
				var leader: String = str(ls.get("leader_id", ""))
				var cur_bid: int = int(ls.get("current_bid", 0))
				var need_bid: int = maxi(1, int(lot.get("reserve", 1))) if leader == "" else (cur_bid + MarketAuctions.bid_step(gd, cur_bid))
				var item_rec: Dictionary = s.db.get_record("items", str(lot.get("item_id", "")))
				var kind: String = str(item_rec.get("kind", lot.get("kind", "")))
				var relevant: bool = kind in ["pill", "herb", "cong_phap", "artifact", "talisman", "beast_egg", "treasure"]
				var can_bid: bool = relevant \
					and str(lot.get("consignor_id", "")) != c.id \
					and leader != c.id \
					and not bool(ls.get("player_passed", false))
				var appraised: int = maxi(need_bid, int(lot.get("v_appraised", lot.get("appraised_value", need_bid))))
				var max_willing: int = mini(c.linh_thach - reserve, int(float(appraised) * 1.35))
				if can_bid and need_bid <= max_willing and need_bid <= c.linh_thach:
					var br: Dictionary = s.auction_bid(aid, need_bid)
					_invalidate_after_action(true)
					if bool(br.get("ok", false)):
						st["auction_bids"] = int(st.get("auction_bids", 0)) + 1
						st.use["auction_bid"] = int(st.use.get("auction_bid", 0)) + 1
						if bool(br.get("lot_settled", false)) and str(Dictionary(br.get("settlement", {})).get("winner_id", "")) == c.id:
							st["auction_wins"] = int(st.get("auction_wins", 0)) + 1
						continue
				var pr: Dictionary = s.auction_pass(aid)
				_invalidate_after_action(true)
				if not bool(pr.get("ok", false)):
					break
			var after_auc: Dictionary = s.db.get_record(MarketAuctions.TABLE, aid)
			if not after_auc.is_empty() and str(after_auc.get("status", "")) == "open":
				s.auction_leave(aid)
				_invalidate_after_action(true)
			return
		# Travel to a reachable `"announced"` auction when holding >= 2,000 LT surplus and not busy traveling.
		if str(st.target) != "" or str(st.get("auction_target_id", "")) != "":
			return
		if c.linh_thach < maxi(2000, reserve + 500) or s.year < int(st.get("next_auction_trip_year", 0)):
			return
		if _auc_cache_announced_soon.is_empty():
			return
		var need_tag: String = str(pl.get("tag", "")) if pl.get("pill", {}).is_empty() else ""
		var need_herbs: Dictionary = {}
		for stt in pl.get("statuses", []):
			if not bool(stt.get("ready", false)):
				var hid: String = str(stt.get("herb", ""))
				if hid != "":
					need_herbs[hid] = true
		var s_now: int = s.season_index()
		var at: Dictionary = s.db.get_record("places", c.location_id)
		var at_tile_v: Variant = at.get("tile", null)
		var has_at_tile: bool = (at_tile_v is Vector2i) or (at_tile_v is Array and (at_tile_v as Array).size() >= 2)
		var at_tile: Vector2i = GameSession._vec2i_from_tile(at_tile_v) if has_at_tile else Vector2i.ZERO
		var best_aid: String = ""
		var best_pid: String = ""
		var best_score: int = 0
		for aid in _auc_cache_announced_soon:
			if done_map.has(aid):
				continue
			var auc: Dictionary = s.db.get_record(MarketAuctions.TABLE, aid)
			if auc.is_empty() or str(auc.get("status", "")) != "announced":
				continue
			var pid: String = str(auc.get("place_id", ""))
			if pid == "" or (pid != c.location_id and not _can_target_place(s, st, pid)):
				continue
			var lead_s: int = int(auc.get("fire_season", -1)) - s_now
			if lead_s < 1 or lead_s > 4:
				continue
			var p_rec: Dictionary = s.db.get_record("places", pid)
			if p_rec.is_empty():
				continue
			if pid != c.location_id and has_at_tile:
				var p_tile_v: Variant = p_rec.get("tile", null)
				if (p_tile_v is Vector2i) or (p_tile_v is Array and (p_tile_v as Array).size() >= 2):
					var p_tile: Vector2i = GameSession._vec2i_from_tile(p_tile_v)
					var dist: int = maxi(absi(p_tile.x - at_tile.x), absi(p_tile.y - at_tile.y))
					if dist > lead_s * 45:
						continue
			var score: int = 0
			var lots: Array = auc.get("lots", []) as Array if auc.get("lots", null) is Array else []
			for raw_l in lots:
				if not (raw_l is Dictionary):
					continue
				var lot: Dictionary = raw_l as Dictionary
				if str(lot.get("status", "pending")) != "pending":
					continue
				var lot_res: int = maxi(1, int(lot.get("reserve", 1)))
				if lot_res > c.linh_thach - reserve:
					continue
				var it_rec: Dictionary = s.db.get_record("items", str(lot.get("item_id", "")))
				var kind: String = str(it_rec.get("kind", lot.get("kind", "")))
				if kind == "pill" and need_tag != "":
					var rec: Dictionary = gd.recipe(str(it_rec.get("template", "")))
					if not rec.is_empty() and str(Dictionary(rec.get("effect", {})).get("tag", "")) == need_tag:
						score = maxi(score, 100)
				elif kind == "herb" and need_herbs.has(str(it_rec.get("template", ""))):
					score = maxi(score, 80)
				elif kind == "storage" and int(it_rec.get("capacity", 0)) > Market.cargo_capacity(gd, s.db, c.id):
					score = maxi(score, 40)
				elif bool(auc.get("is_great_seat", false)) and c.realm_index >= 2 and kind in ["pill", "herb", "cong_phap", "artifact", "treasure"]:
					score = maxi(score, 30)
			if score > best_score:
				best_score = score
				best_aid = aid
				best_pid = pid
		if best_aid != "":
			st["auction_target_id"] = best_aid
			st["auction_target_place"] = best_pid
			st["next_auction_trip_year"] = s.year + 4
			if best_pid != c.location_id:
				st.target = best_pid


	## Lightweight Sect Beast Hall hook (0-season): purchases one starter beast egg when affordable
	## and the player owns no beasts or unhatched eggs yet.
	func _invest_buy_starter_companion(s: GameSession, st: Dictionary, reserve: int) -> void:
		if s.beasts == null or s.market == null or s.year < int(st.get("next_companion_buy_year", 0)):
			return
		var c: Character = s.player
		if not s.beasts.owned(c).is_empty():
			return
		for it in s.db.items_of(c.id):
			if str(it.get("kind", "")) == "beast_egg":
				return
		var cand_sects: Array[String] = []
		if c.sect_id != "":
			cand_sects.append(c.sect_id)
		var here: Dictionary = s.db.get_record("places", c.location_id)
		for k in ["sect_id", "holder"]:
			var sid: String = str(here.get(k, ""))
			if sid != "" and not cand_sects.has(sid) and not s.db.get_record("sects", sid).is_empty():
				cand_sects.append(sid)
		for sid in cand_sects:
			var offers: Array = s.market.sect_beast_hall_offers(sid)
			for raw_off in offers:
				if not (raw_off is Dictionary):
					continue
				var off: Dictionary = raw_off as Dictionary
				if str(off.get("offer_kind", "")) != "beast_egg":
					continue
				var price: int = int(off.get("price", 0))
				if price <= 0 or c.linh_thach - price < reserve + 100:
					continue
				var br: Dictionary = s.buy_sect_starter_companion(sid, "beast_egg")
				_invalidate_after_action()
				if bool(br.get("ok", false)):
					st["companions_bought"] = int(st.get("companions_bought", 0)) + 1
					st.use["buy_companion"] = int(st.use.get("buy_companion", 0)) + 1
					st["next_companion_buy_year"] = s.year + 20
					return
				st["next_companion_buy_year"] = s.year + 3
				return


	## Lightweight beast hatching hook (1-season): hatches an owned beast_egg when no beast is owned yet.
	func _invest_hatch_beast(s: GameSession, st: Dictionary, reserve: int) -> bool:
		if s.beasts == null or s.year < int(st.get("next_hatch_year", 0)):
			return false
		var c: Character = s.player
		if not s.beasts.owned(c).is_empty() or c.linh_thach < reserve:
			return false
		for it in s.db.items_of(c.id):
			if str(it.get("kind", "")) != "beast_egg":
				continue
			var hr: Dictionary = _sim_hatch_beast(s, str(it.id))
			if bool(hr.get("ok", false)):
				st["beasts_hatched"] = int(st.get("beasts_hatched", 0)) + 1
				st.use["hatch_beast"] = int(st.use.get("hatch_beast", 0)) + 1
				return true
			st["next_hatch_year"] = s.year + 2
			return false
		return false


	## Lightweight Talisman drawing hook (1-season): draws a basic combat/prep talisman occasionally
	## when surplus materials and LT are available.
	func _invest_draw_talisman(s: GameSession, st: Dictionary, reserve: int) -> bool:
		if s.talismans == null or s.year < int(st.get("next_talisman_year", 0)):
			return false
		if int(st.get("talismans_drawn", 0)) >= 6:
			return false
		var c: Character = s.player
		if c.linh_thach < reserve + 30:
			return false
		var phu_lv: int = c.skill_level(s.talismans.skill())
		var target_tier: int = mini(c.realm_index, phu_lv / 2)
		var sh: StatSheet = _sheet(s)
		for tid in ["kim_cuong", "hoa_cau", "liet_hoa_phu", "canh_kim_phu"]:
			var pv: Dictionary = s.talismans.preview_draw(c, sh, tid, target_tier)
			if not bool(pv.get("ok", false)):
				continue
			var ink: int = int(pv.get("ink", 0))
			if c.linh_thach - ink < reserve + 20:
				continue
			var dr: Dictionary = _sim_draw_talisman(s, {"template_id": tid, "tier": target_tier})
			if bool(dr.get("ok", false)):
				st["talismans_drawn"] = int(st.get("talismans_drawn", 0)) + 1
				st.use["draw_talisman"] = int(st.use.get("draw_talisman", 0)) + 1
				st["next_talisman_year"] = s.year + 6
				return true
		st["next_talisman_year"] = s.year + 2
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
				var ok_ra: bool = bool(s.raise_abode().ok)
				_invalidate_after_action()
				return ok_ra
			return false
		if c.linh_thach < reserve * 2:
			return false
		var ok_tr: bool = bool(s.take_residence(g + 1, true).ok)
		_invalidate_after_action()
		return ok_tr


	func equip_idle(s: GameSession) -> void:
		var c: Character = s.player
		var idle: Array = s.db.items_of(c.id).filter(func(i): return i.kind == "artifact" and not c.equipped.has(i.id))
		for it in idle:
			s.equip(it.id)
			_invalidate_after_action()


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
				_sim_use_item(s, it.id)
				return


	func maybe_shop(s: GameSession, st: Dictionary, pl: Dictionary) -> bool:
		if pl.is_empty() or s.year < int(st.next_trip_year) or not pl.pill.is_empty():
			return false
		var need: bool = false
		for stt in pl.statuses:
			if not stt.ready and stt.command == "" and not str(stt.text).contains("growing"):
				need = true
		if not need and _needs_alchemy_training(s, pl):
			var c: Character = s.player
			var tu_khi: Dictionary = gd.recipe("tu_khi_dan")
			var thanh_doc: Dictionary = gd.recipe("thanh_doc_dan")
			var can_craft_train: bool = (not tu_khi.is_empty() and s.alchemy.find_ingredients(c, tu_khi).ok) \
				or (not thanh_doc.is_empty() and s.alchemy.find_ingredients(c, thanh_doc).ok)
			var growing_train: bool = s.field.planted(c).values().any(func(h): return h.template == "ngung_khi_thao" or h.template == "thanh_tam_lien")
			if not can_craft_train and (not growing_train or c.skill_level(Alchemy.SKILL) + 1 < int(pl.recipe.get("min_level", 1))) and c.linh_thach >= 12:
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
		var pid: String = str(place.id)
		if not s.market.is_market_open_to_player(pid, s.player.sect_id):
			return false
		var need_lt: int = money_needed(s, pl)
		_maybe_buy_storage_here(s, need_lt)
		var sh: StatSheet = _sheet(s)
		var stock: Array = s.market.stock(pid)
		var bought: int = 0
		if s.player.linh_thach > need_lt:
			for it in stock:
				if it.kind == "material" and bought < 3 and s.market.buy_price(s.player, sh, it, pid) * 4 <= s.player.linh_thach - need_lt:
					if _sim_buy(s, it.id).ok:
						bought += 1
						if bought >= 3:
							break
		var stock_dirty: bool = bought > 0
		if _needs_alchemy_training(s, pl) and s.player.linh_thach > 5:
			if stock_dirty:
				stock = s.market.stock(pid)
				stock_dirty = false
			var tu_khi: Dictionary = gd.recipe("tu_khi_dan")
			var train_bought: int = 0
			for it in stock:
				if train_bought >= 4:
					break
				if it.kind != "herb":
					continue
				if str(it.template) != "ngung_khi_thao" and str(it.template) != "thanh_tam_lien":
					continue
				var price_t: int = s.market.buy_price(s.player, sh, it, pid)
				if price_t <= 0 or s.player.linh_thach - price_t < 5:
					continue
				if not tu_khi.is_empty() and s.alchemy.find_ingredients(s.player, tu_khi).ok and train_bought >= 2:
					break
				if _sim_buy(s, it.id).ok:
					train_bought += 1
					stock_dirty = true
		var unready_herbs: Dictionary = {}
		for stt in pl.statuses:
			if not bool(stt.ready):
				unready_herbs[str(stt.herb)] = true
		if stock_dirty:
			stock = s.market.stock(pid)
		var pl_tag: String = str(pl.tag)
		for it in stock:
			var kind_s: String = str(it.kind)
			if kind_s == "pill":
				var rec: Dictionary = gd.recipe(str(it.get("template", "")))
				if not rec.is_empty() and str(rec.get("effect", {}).get("tag", "")) == pl_tag:
					if s.market.buy_price(s.player, sh, it, pid) <= s.player.linh_thach:
						_sim_buy(s, it.id)
						return false
			elif kind_s == "herb" and unready_herbs.has(str(it.template)):
				if s.market.buy_price(s.player, sh, it, pid) <= s.player.linh_thach:
					_sim_buy(s, it.id)
					return false
		return false


	func travel_step(s: GameSession, st: Dictionary) -> void:
		st.use["travel"] = int(st.use.get("travel", 0)) + 1
		var dest: String = str(st.target)
		if s.knowledge != null:
			var r: Dictionary = _sim_travel(s, dest)
			if not bool(r.get("ok", false)):
				var u: Dictionary = st.get("unreachable", {})
				u[dest] = s.year
				st["unreachable"] = u
				_unreach_ver += 1
				st.target = ""
			elif s.player.location_id == dest:
				st.target = ""
			return
		var hop: String = Advisor.next_hop(s, s.player.location_id, dest)
		if hop == "":
			var u2: Dictionary = st.get("unreachable", {})
			u2[dest] = s.year
			st["unreachable"] = u2
			_unreach_ver += 1
			st.target = ""
			return
		var r2: Dictionary = _sim_travel(s, hop)
		if not bool(r2.get("ok", false)):
			var u3: Dictionary = st.get("unreachable", {})
			u3[dest] = s.year
			st["unreachable"] = u3
			_unreach_ver += 1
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
		var loop_totals := {
			"perk_picks": 0, "way_glimpses": 0, "relocations": 0,
			"mastery_picks": 0, "way_nodes": 0, "talismans_drawn": 0,
			"gp_pledges": 0, "gp_pledged_lt": 0, "gp_accesses": 0,
			"auctions_entered": 0, "auction_bids": 0, "auction_wins": 0,
			"companions_bought": 0, "beasts_hatched": 0,
		}
		var total_wg: float = 0.0
		var total_sim: float = 0.0
		var total_bot: float = 0.0
		var total_seasons: int = 0
		var total_turns: int = 0
		var slowest_life: String = ""
		var slowest_s: float = 0.0
		for r in rows:
			for lk in loop_totals.keys():
				loop_totals[lk] = int(loop_totals[lk]) + int(r.get(lk, 0))
			var r_wg: float = float(r.get("worldgen_s", 0.0))
			var r_sim: float = float(r.get("sim_s", 0.0))
			var r_bot: float = float(r.get("bot_logic_s", 0.0))
			total_wg += r_wg
			total_sim += r_sim
			total_bot += r_bot
			total_seasons += int(r.get("seasons", 0))
			total_turns += int(r.get("turns", 0))
			var r_sum: float = r_wg + r_sim + r_bot
			if r_sum >= slowest_s:
				slowest_s = r_sum
				slowest_life = "seed=%d origin=%s" % [int(r.get("seed", 0)), str(r.get("origin", ""))]
		return {
			"probe": "autoplay",
			"policy": policy,
			"edge": edge_on,
			"dao": dao_id,
			"tribulation": tribulation_on,
			"ratings": ratings_on,
			"world_size": world_size,
			"lives_count": rows.size(),
			"elapsed_s": elapsed_s,
			"per_gate": per_gate,
			"attempts_by_gate": attempts_by_gate,
			"per_step": per_step,
			"by_origin": by_origin,
			"loop_totals": loop_totals,
			"timing": {
				"worldgen_s": snappedf(total_wg, 0.001),
				"sim_s": snappedf(total_sim, 0.001),
				"bot_logic_s": snappedf(total_bot, 0.001),
				"seasons": total_seasons,
				"turns": total_turns,
				"slowest_life": slowest_life,
				"slowest_s": snappedf(slowest_s, 0.001),
			},
		}


	func format_summary_lines(rows: Array, origins: Array, summary: Dictionary) -> PackedStringArray:
		var out: PackedStringArray = PackedStringArray()
		var dao_suffix: String = ("; dao %s" % dao_id) if dao_id != "" else ""
		out.append("Summary (median ages; n = lives; edge %s; tribulation %s; policy %s; world %d%s):" % [
			"on" if edge_on else "off", "on" if tribulation_on else "off", policy, world_size, dao_suffix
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
				"perk_picks": int(r.get("perk_picks", 0)),
				"way_glimpses": int(r.get("way_glimpses", 0)),
				"relocations": int(r.get("relocations", 0)),
				"mastery_picks": int(r.get("mastery_picks", 0)),
				"way_nodes": int(r.get("way_nodes", 0)),
				"talismans_drawn": int(r.get("talismans_drawn", 0)),
				"gp_pledges": int(r.get("gp_pledges", 0)),
				"gp_pledged_lt": int(r.get("gp_pledged_lt", 0)),
				"gp_accesses": int(r.get("gp_accesses", 0)),
				"auctions_entered": int(r.get("auctions_entered", 0)),
				"auction_bids": int(r.get("auction_bids", 0)),
				"auction_wins": int(r.get("auction_wins", 0)),
				"companions_bought": int(r.get("companions_bought", 0)),
				"beasts_hatched": int(r.get("beasts_hatched", 0)),
				"dao_requested": str(r.get("dao_requested", dao_id)),
				"dao_unlocked": bool(r.get("dao_unlocked", false)),
				"dao_nodes": int(r.get("dao_nodes", 0)),
				"ways_unlocked": Array(r.get("ways_unlocked", [])).duplicate(),
				"home": str(r.get("home", "")),
				"cause": str(r.cause),
				"worldgen_s": float(r.get("worldgen_s", 0.0)),
				"sim_s": float(r.get("sim_s", 0.0)),
				"bot_logic_s": float(r.get("bot_logic_s", 0.0)),
				"seasons": int(r.get("seasons", 0)),
				"turns": int(r.get("turns", 0)),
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
