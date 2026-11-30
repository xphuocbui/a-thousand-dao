extends DaoTestSuite
## Slice 2D verification: ADR-0014 canonical S1-S11 execution order, S11 Spring pruning &
## Rule 19 exemptions, S5 RatingService.world_fight() path, 8-season determinism, and
## multi-session + save/load cache isolation.

static var _small_gd_off: GameData
static var _small_gd_on: GameData
static var _base_world_dump_101: Dictionary = {}
static var _base_world_year_101: int = 0
static var _base_world_rng_state_101: int = 0


static func _gd_small(ratings_enabled: bool = false, force_duel: bool = false) -> GameData:
	if not force_duel and not ratings_enabled and _small_gd_off != null:
		return _small_gd_off
	if not force_duel and ratings_enabled and _small_gd_on != null:
		return _small_gd_on
	var base := GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 30
	wg["people"]["world_cultivators_min"] = 0
	if force_duel:
		wg["tick"]["event_chance_per_season"] = 1.0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = ratings_enabled
	rk["season_fight_budget"] = 120
	rk["worldgen_fight_budget"] = 60
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	gd.freeze()
	if not force_duel:
		if ratings_enabled:
			_small_gd_on = gd
		else:
			_small_gd_off = gd
	return gd


static func _wire_ticker(gd: GameData, db: WorldDB, ratings_on: bool = false) -> WorldTicker:
	var tree: DaoDoTree = TestFixtures.tree()
	var items := ItemFactory.new(gd)
	var builds := BuildGenerator.new(gd, tree, db)
	var ticker := WorldTicker.new(gd, db, builds)
	var ratings: RatingService = null
	if ratings_on:
		ratings = RatingService.new(gd, db)
		ratings.sheet_fn = builds.sheet_of
		ticker.ratings = ratings
	var templates := EventTemplateSource.new(gd, db, builds)
	var validator := EventValidator.new(gd, db, builds)
	var resolver := EventResolver.new(gd, db, builds, items)
	resolver.ratings = ratings
	var engine := EventEngine.new(gd, db, builds, templates, validator, resolver)
	engine.ratings = ratings
	ticker.event_engine = engine
	return ticker


func _build_world(gd: GameData, seed_v: int) -> Dictionary:
	var r := rng(seed_v)
	var builder := WorldBuilder.new(gd, TestFixtures.tree())
	var db: WorldDB = builder.generate(r, str(seed_v))
	return {"db": db, "year": builder.current_year, "rng": r}


func _clone_base_world_101(gd: GameData) -> Dictionary:
	if _base_world_dump_101.is_empty():
		var built: Dictionary = _build_world(gd, 101)
		_base_world_dump_101 = (built.db as WorldDB).to_dict()
		_base_world_year_101 = int(built.year)
		_base_world_rng_state_101 = (built.rng as RandomNumberGenerator).state
	var r := rng(101)
	r.state = _base_world_rng_state_101
	return {
		"db": WorldDB.from_dict(_base_world_dump_101, true),
		"year": _base_world_year_101,
		"rng": r,
	}


func _tick_n(ticker: WorldTicker, r: RandomNumberGenerator, start_year: int, start_season: int, n_seasons: int, spy: int) -> Dictionary:
	var y: int = start_year
	var s: int = start_season
	var news_count: int = 0
	for _i in n_seasons:
		var evs: Array = ticker.tick(r, y, s)
		news_count += evs.size()
		s += 1
		if s >= spy:
			s = 0
			y += 1
	return {"year": y, "season": s, "news_count": news_count}


# --- 1. Canonical S1-S11 execution order & S11 Spring pruning (Rule 19 exemptions) -----------------

func test_canonical_s1_to_s11_step_order_adr_0014() -> void:
	var gd: GameData = _gd_small(false)
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Test Place", "density": 1.0})
	db.put("people", {"id": "p1", "name": "A", "alive": true, "location_id": "l1", "age": 20.0, "realm_index": 0, "stage": 0, "power": 50.0, "thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"kim": 40}, "variants": {}}})
	var ticker := WorldTicker.new(gd, db, BuildGenerator.new(gd, TestFixtures.tree(), db))
	var steps: Array = []
	ticker.trace_steps = steps
	ticker.tick(rng(401), 200, 0)
	var expected: Array = [
		"S1",
		"S2_spring",
		"S2_people",
		"S3_sects",
		"S4_admission",
		"S4b_beasts",
		"S5_duels",
		"S6_map_prod",
		"S6_provinces",
		"S6_abode",
		"S6_beasts",
		"S6_map_change",
		"S7_economy",
		"S7_money",
		"S8_interact_events",
		"S8b_ties",
		"S9_traits",
		"S10_news",
		"S11_prune",
	]
	assert_eq(steps, expected, "WorldTicker.tick must execute exact ADR-0014 S1-S11 order")


func test_s11_spring_prunes_old_non_news_and_preserves_rule_19_exemptions() -> void:
	var gd: GameData = _gd_small(false)
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Test Place", "density": 1.0})
	db.put("people", {
		"id": "p_player", "name": "Player", "alive": true, "is_player": true, "location_id": "l1",
		"age": 25.0, "realm_index": 0, "stage": 0, "power": 50.0,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"kim": 40}, "variants": {}},
	})
	db.put("people", {
		"id": "p_stranger", "name": "Stranger", "alive": true, "location_id": "l1",
		"age": 25.0, "realm_index": 0, "stage": 0, "power": 50.0,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"moc": 40}, "variants": {}},
	})
	db.put("people", {
		"id": "p_stranger_b", "name": "Stranger B", "alive": true, "location_id": "l1",
		"age": 25.0, "realm_index": 0, "stage": 0, "power": 50.0,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"thuy": 40}, "variants": {}},
	})

	# Cutoff at year 200 with default news_keep_years = 50 is 150.
	var ev_prunable: String = db.log_event(100, 0, "tick_duel", "old non-news duel", ["p_stranger"], [], [], {"news": false})
	var ev_recent: String = db.log_event(180, 0, "tick_duel", "recent non-news duel", ["p_stranger"], [], [], {"news": false})
	var ev_news: String = db.log_event(100, 0, "tick_duel", "old news duel", ["p_stranger"], [], [], {"news": true})
	var ev_player: String = db.log_event(100, 0, "tick_duel", "old player duel", ["p_player", "p_stranger"], [], [], {"news": false})
	var ev_tie_cause: String = db.log_event(100, 0, "tick_duel", "old tie cause", ["p_stranger", "p_stranger_b"], [], [], {"news": false})
	var ev_milestone_type: String = db.log_event(100, 0, "realm_breakthrough", "old milestone type", ["p_stranger"], [], [], {"news": false})
	var ev_milestone_flag: String = db.log_event(100, 0, "custom_event", "old milestone flag", ["p_stranger"], [], [], {"news": false, "milestone": true})
	var ev_chronicle: String = db.log_event(100, 0, "chronicle", "old chronicle", ["p_stranger"], [], [], {"news": false})

	# Active tie referencing ev_tie_cause (matches ties.gd schema).
	db.add("ties", {
		"a": "p_stranger", "b": "p_stranger_b", "pin": {}, "feud": {}, "debt": {},
		"soft": {"kind": "rival", "s": 80.0, "set": MapChange.abs_season(200, 0), "cause": {"kind": "fight", "event": ev_tie_cause}},
	})

	var ticker := WorldTicker.new(gd, db, BuildGenerator.new(gd, TestFixtures.tree(), db))

	# Non-Spring season (Summer = 1): S11 must NOT prune anything.
	ticker.tick(rng(402), 200, 1)
	assert_eq(ticker.last_pruned_events, 0, "S11 pruning runs only in Spring (season == 0)")
	assert_true(db.has_record("events", ev_prunable), "non-Spring tick leaves old event intact")

	# Spring season (season == 0): S11 prunes ONLY the old non-exempt non-news event.
	ticker.tick(rng(403), 200, 0)
	assert_eq(ticker.last_pruned_events, 1, "exactly 1 old non-exempt event pruned in Spring")
	assert_false(db.has_record("events", ev_prunable), "old non-news non-exempt event pruned from events table")
	var stranger_eids: Array = db.events_of("p_stranger").map(func(e): return str(e.id))
	assert_false(stranger_eids.has(ev_prunable), "pruned event removed from WorldDB._event_index")

	# Rule 19 exemptions preserved.
	assert_true(db.has_record("events", ev_recent), "recent non-news event within keep_years preserved")
	assert_true(db.has_record("events", ev_news), "old news:true event preserved")
	assert_true(db.has_record("events", ev_player), "old player-involving event preserved")
	assert_true(db.has_record("events", ev_tie_cause), "old active tie-cause event preserved")
	assert_true(db.has_record("events", ev_milestone_type), "old realm_breakthrough milestone preserved")
	assert_true(db.has_record("events", ev_milestone_flag), "old data.milestone event preserved")
	assert_true(db.has_record("events", ev_chronicle), "old chronicle event preserved")


# --- 2. S5 RatingService.world_fight() path when combat_rankings.enabled == true -------------------

func test_s5_duels_use_rating_service_world_fight_cleanly() -> void:
	var gd: GameData = _gd_small(true, true)
	var built: Dictionary = _clone_base_world_101(gd)
	var db: WorldDB = built.db
	var r: RandomNumberGenerator = built.rng
	var year: int = int(built.year)
	var ticker: WorldTicker = _wire_ticker(gd, db, true)
	assert_true(ticker.ratings != null and ticker.ratings.enabled(), "ratings enabled on ticker")

	var evs_before: int = db.count("events")
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	_tick_n(ticker, r, year, 0, 2, spy)

	var duel_events: Array = db.find("events", func(e): return str(e.get("type", "")) == "tick_duel")
	assert_true(duel_events.size() >= 2, "forced S5 duels ran both seasons via RatingService.world_fight")
	assert_true(db.count("events") > evs_before, "events logged cleanly with ratings enabled")
	assert_true(db.count("ratings") > 0, "RatingService initialized provisional ratings during S5 world_fight")


# --- 3. Same-seed determinism across 8 seasons -----------------------------------------------------

func test_same_seed_determinism_across_8_seasons() -> void:
	var gd: GameData = _gd_small(false)
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))

	var w1: Dictionary = _clone_base_world_101(gd)
	var db1: WorldDB = w1.db
	var t1: WorldTicker = _wire_ticker(gd, db1, false)
	var res1: Dictionary = _tick_n(t1, w1.rng, int(w1.year), 0, 8, spy)
	var dump1: String = JSON.stringify(db1.to_dict(), "", true, true)

	var w2: Dictionary = _clone_base_world_101(gd)
	var db2: WorldDB = w2.db
	var t2: WorldTicker = _wire_ticker(gd, db2, false)
	var res2: Dictionary = _tick_n(t2, w2.rng, int(w2.year), 0, 8, spy)
	var dump2: String = JSON.stringify(db2.to_dict(), "", true, true)

	assert_eq(res1.news_count, res2.news_count, "8-season news count identical")
	assert_eq(dump1.hash(), dump2.hash(), "8-season WorldDB state hash bit-identical")
	assert_true(dump1 == dump2, "8-season WorldDB to_dict() JSON bit-identical")


# --- 4. Cache isolation across two consecutive worlds/sessions + save/load round-trip --------------

func test_cache_isolation_across_sessions_and_save_load_roundtrip() -> void:
	var gd: GameData = _gd_small(false)
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))

	# Reference uninterrupted 8-season run on World A (seed 101).
	var ref_w: Dictionary = _clone_base_world_101(gd)
	var ref_db: WorldDB = ref_w.db
	var ref_t: WorldTicker = _wire_ticker(gd, ref_db, false)
	_tick_n(ref_t, ref_w.rng, int(ref_w.year), 0, 8, spy)
	var ref_json: String = JSON.stringify(ref_db.to_dict(), "", true, true)

	# Split run: tick World A for 4 seasons, serialize via to_dict().
	var split_w: Dictionary = _clone_base_world_101(gd)
	var db_a1: WorldDB = split_w.db
	var rng_a: RandomNumberGenerator = split_w.rng
	var t_a1: WorldTicker = _wire_ticker(gd, db_a1, false)
	var mid: Dictionary = _tick_n(t_a1, rng_a, int(split_w.year), 0, 4, spy)
	var saved_dump: Dictionary = db_a1.to_dict()
	var saved_rng_state: int = rng_a.state

	# Interleave a completely different World B (seed 202) for 4 seasons to exercise every static cache.
	var wb: Dictionary = _build_world(gd, 202)
	var db_b: WorldDB = wb.db
	var t_b: WorldTicker = _wire_ticker(gd, db_b, false)
	_tick_n(t_b, wb.rng, int(wb.year), 0, 4, spy)
	var b_json: String = JSON.stringify(db_b.to_dict(), "", true, true)
	assert_true(b_json != ref_json, "interleaved World B has distinct world state")

	# Reload World A from saved_dump on a fresh WorldDB instance and resume for the remaining 4 seasons.
	var db_a2: WorldDB = WorldDB.from_dict(saved_dump, true)
	var rng_a2 := rng(101)
	rng_a2.state = saved_rng_state
	var t_a2: WorldTicker = _wire_ticker(gd, db_a2, false)
	_tick_n(t_a2, rng_a2, int(mid.year), int(mid.season), 4, spy)
	var resumed_json: String = JSON.stringify(db_a2.to_dict(), "", true, true)

	assert_eq(resumed_json.hash(), ref_json.hash(), "save/load + interleaved session produces identical state hash")
	assert_true(resumed_json == ref_json, "save/load + interleaved session has zero static cache pollution")
