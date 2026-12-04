extends DaoTestSuite
## Slice 2D verification: ADR-0014 canonical S1-S11 execution order, S11 Spring pruning &
## Rule 19 exemptions, S5 RatingService.world_fight() path, 8-season determinism, and
## multi-session + save/load cache isolation.

static var _small_gd_off: GameData
static var _small_gd_on: GameData
static var _small_gd_on_duel: GameData
static var _base_world_dump_101: Dictionary = {}
static var _base_world_year_101: int = 0
static var _base_world_rng_state_101: int = 0
static var _ref_8s_json_101: String = ""


static func _gd_small(ratings_enabled: bool = false, force_duel: bool = false) -> GameData:
	if not force_duel and not ratings_enabled and _small_gd_off != null:
		return _small_gd_off
	if not force_duel and ratings_enabled and _small_gd_on != null:
		return _small_gd_on
	if force_duel and ratings_enabled and _small_gd_on_duel != null:
		return _small_gd_on_duel
	var base: GameData = TestFixtures.game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 12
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
	if force_duel and ratings_enabled:
		_small_gd_on_duel = gd
	elif not force_duel:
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


func _clone_base_world_101(_gd: GameData = null) -> Dictionary:
	if _base_world_dump_101.is_empty():
		var built: Dictionary = _build_world(_gd_small(false), 101)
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
	assert_eq(db.count("ratings"), 0, "RatingService.world_fight() uses peek_person() without mutating WorldDB ratings during S5")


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
	_ref_8s_json_101 = dump1


# --- 4. Cache isolation across two consecutive worlds/sessions + save/load round-trip --------------

func test_cache_isolation_across_sessions_and_save_load_roundtrip() -> void:
	var gd: GameData = _gd_small(false)
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))

	# Reference uninterrupted 8-season run on World A (seed 101) — reused from determinism test when already computed.
	var ref_json: String = _ref_8s_json_101
	if ref_json == "":
		var ref_w: Dictionary = _clone_base_world_101(gd)
		var ref_db: WorldDB = ref_w.db
		var ref_t: WorldTicker = _wire_ticker(gd, ref_db, false)
		_tick_n(ref_t, ref_w.rng, int(ref_w.year), 0, 8, spy)
		ref_json = JSON.stringify(ref_db.to_dict(), "", true, true)
		_ref_8s_json_101 = ref_json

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


# --- 5. ADR-0014 S11 dead-stranger compaction, Rule 19 exemptions, and _kids_ix sweep -------------

func _make_dead_npc(pid: String, death_year: int, extras: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": "NPC " + pid,
		"gender": "male",
		"alive": false,
		"realm_index": 1,
		"stage": 2,
		"sect_id": "s1",
		"sect_rank": "noi_mon",
		"age": 95.0,
		"born_year": death_year - 95,
		"death_year": death_year,
		"death_season": 2,
		"death_cause": "Thọ nguyên cạn kiệt",
		"killer_id": "",
		"heir_id": "p_heir",
		"location_id": "l1",
		"parent_id": "p_par",
		"tree_nodes": [1, 2, 3, 4],
		"tree_points": 0,
		"techniques": {"t1": {"layer": 3, "def": {"layers": 6}}},
		"aux_tech": ["t2", ""],
		"skills": {"dan_dao": {"level": 2, "xp": 0.0}},
		"diagram": {"id": "d1", "level": 1, "placement": []},
		"equipped": ["i1"],
		"equip_slots": {"i1": "weapon"},
		"npc_traits": {"personality": ["cautious"], "calling": "alchemist", "gained": []},
		"linh_can": {"elements": {"kim": 60.0}, "variants": {}, "road": {}},
		"thien_phu": {"ngo_tinh": 55, "khi_van": 50},
		"power": 123.4,
	}
	for k in extras:
		rec[k] = extras[k]
	return rec


func test_s11_spring_compacts_old_dead_strangers_and_honors_rule_19_exemptions() -> void:
	var gd: GameData = _gd_small(false)
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Test Place", "density": 1.0})
	db.put("people", {
		"id": "p_player", "name": "Player", "alive": true, "is_player": true, "location_id": "l1",
		"age": 25.0, "realm_index": 0, "stage": 0, "power": 50.0,
		"met_list": ["p_met_cur"],
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"kim": 40.0}, "variants": {}, "road": {}},
	})
	# Prior dead player life (exempt + its met_list also exempt).
	db.put("people", _make_dead_npc("p_prior_life", 150, {"is_player": true, "met_list": ["p_met_prior"]}))

	# Compaction boundary cases at year 200 with retain_full_years = 10:
	db.put("people", _make_dead_npc("p_stranger_11y", 189, {"killer_id": "p_killer"}))   # 11y > 10 -> compact!
	db.put("ratings", {"id": "p_stranger_11y", "r": 1200.0})
	db.put("people", _make_dead_npc("p_stranger_10y", 190))                             # 10y == 10 -> keep!
	db.put("people", _make_dead_npc("p_stranger_9y", 191))                              # 9y < 10 -> keep!

	# Rule 19 exemptions (all dead 30 years, year 170):
	db.put("people", _make_dead_npc("p_cast", 170, {"cast_key": "hero_1"}))
	db.put("people", _make_dead_npc("p_fixed", 170, {"fixed": true}))
	db.put("people", _make_dead_npc("p_met_cur", 170))
	db.put("people", _make_dead_npc("p_met_prior", 170))
	db.put("people", _make_dead_npc("p_met_flag", 170, {"met_player": true}))
	db.put("people", _make_dead_npc("p_att", 170, {"attitude": -15}))
	db.put("people", _make_dead_npc("p_past_tie", 170))
	db.put("people", _make_dead_npc("p_chronicle", 170))
	db.put("people", _make_dead_npc("p_quest", 170))
	db.put("people", _make_dead_npc("p_story", 170))
	db.put("people", _make_dead_npc("p_flag", 170))
	db.put("people", _make_dead_npc("p_tie_ep", 170))
	db.put("people", _make_dead_npc("p_milestone", 170, {"player_milestones": {"first_hoa_than": true}}))

	db.log_event(160, 0, "chronicle", "Great war", ["p_chronicle"], ["l1"], [], {"chronicle": true})
	db.add("quests", {"id": "d1", "status": "active", "offerer_id": "p_quest"})
	db.add("event_stories", {"id": "a1", "status": "active", "root_id": "p_story"})
	db.add("event_flags", {"id": "f1", "scope_id": "p_flag"})
	db.add("ties", {"a": "p_tie_ep", "b": "p_player", "pin": {"kin": true}, "feud": {}, "debt": {}, "soft": {}})

	var ticker := WorldTicker.new(gd, db, BuildGenerator.new(gd, TestFixtures.tree(), db))
	ticker.past_ties = [{"person_id": "p_past_tie", "kind": "friend"}]

	# Non-Spring (Summer): must NOT compact.
	ticker.tick(rng(501), 200, 1)
	assert_eq(ticker.last_compacted_people, 0, "non-Spring S11 does not compact dead strangers")
	assert_true(db.get_record("people", "p_stranger_11y").has("tree_nodes"), "heavy payload intact in Summer")

	# Spring: compacts ONLY p_stranger_11y.
	ticker.tick(rng(502), 200, 0)
	assert_eq(ticker.last_compacted_people, 1, "exactly 1 old non-exempt dead stranger compacted in Spring")

	var stub: Dictionary = db.get_record("people", "p_stranger_11y")
	assert_true(bool(stub.get("compacted", false)), "compacted flag set on stub")
	assert_false(bool(stub.get("alive", true)), "stub stays alive == false")
	assert_eq(str(stub.get("name", "")), "NPC p_stranger_11y", "stub keeps name")
	assert_eq(int(stub.get("realm_index", -1)), 1, "stub keeps realm_index")
	assert_eq(int(stub.get("stage", -1)), 2, "stub keeps stage")
	assert_eq(str(stub.get("sect_id", "")), "s1", "stub keeps sect_id")
	assert_eq(int(stub.get("born_year", -1)), 94, "stub keeps born_year")
	assert_eq(int(stub.get("death_year", -1)), 189, "stub keeps death_year")
	assert_eq(int(stub.get("death_season", -1)), 2, "stub keeps death_season")
	assert_eq(str(stub.get("death_cause", "")), "Thọ nguyên cạn kiệt", "stub keeps death_cause")
	assert_eq(str(stub.get("killer_id", "")), "p_killer", "stub keeps killer_id")
	assert_eq(str(stub.get("heir_id", "")), "p_heir", "stub keeps heir_id")
	assert_eq(str(stub.get("location_id", "")), "l1", "stub keeps location_id")
	assert_eq(str(stub.get("parent_id", "")), "p_par", "stub keeps parent_id")
	for stripped in ["tree_nodes", "techniques", "skills", "diagram", "equipped", "equip_slots", "aux_tech", "npc_traits", "linh_can", "thien_phu", "power"]:
		assert_false(stub.has(stripped), "stub stripped heavy key '%s'" % stripped)
	assert_false(db.has_record("ratings", "p_stranger_11y"), "compacted stranger rating removed")
	assert_eq(Character.validate_dict(stub), "", "stub passes Character.validate_dict")

	# Save/load round-trip resolves stub cleanly.
	var reloaded := WorldDB.from_dict(db.to_dict(), true)
	assert_eq(str(reloaded.get_record("people", "p_stranger_11y").get("name", "")), "NPC p_stranger_11y", "stub survives save/load")

	# Boundary and all Rule 19 exemptions remain uncompacted with full build payloads.
	var kept_ids: Array = [
		"p_stranger_10y", "p_stranger_9y", "p_prior_life", "p_cast", "p_fixed",
		"p_met_cur", "p_met_prior", "p_met_flag", "p_att", "p_past_tie",
		"p_chronicle", "p_quest", "p_story", "p_flag", "p_tie_ep", "p_milestone",
	]
	for kid in kept_ids:
		var krec: Dictionary = db.get_record("people", str(kid))
		assert_false(bool(krec.get("compacted", false)), "%s must NOT be compacted" % str(kid))
		assert_true(krec.has("tree_nodes"), "%s retains full build payload" % str(kid))

	# Second Spring pass does not re-compact already-compacted stub.
	ticker.tick(rng(503), 201, 0)
	assert_eq(ticker.last_compacted_people, 1, "p_stranger_10y becomes 11y old at year 201 and compacts once")
	assert_true(bool(db.get_record("people", "p_stranger_10y").get("compacted", false)), "p_stranger_10y compacted at 11y")


func test_s11_sweep_dead_kids_index_and_player_id_o1() -> void:
	var db := WorldDB.new()
	db.put("people", {"id": "p_live_par", "alive": true, "name": "Live Parent"})
	db.put("people", {"id": "p_dead_par_empty", "alive": false, "name": "Dead Parent Empty"})
	db.put("people", {"id": "p_dead_par_exempt", "alive": false, "name": "Dead Parent Exempt"})
	db.put("people", {"id": "p_kid_live1", "alive": true, "parent_id": "p_live_par"})
	db.put("people", {"id": "p_kid_dead1", "alive": false, "parent_id": "p_dead_par_empty"})
	db.put("people", {"id": "p_kid_dead2", "alive": false, "parent_id": "p_dead_par_exempt"})
	db.put("people", {"id": "p_kid_live2", "alive": true, "parent_id": "p_dead_par_exempt"})

	# Warm _kids_ix.
	assert_eq(db.children_of("p_live_par"), ["p_kid_live1"], "living parent child before sweep")
	assert_eq(db.children_of("p_dead_par_empty"), [], "dead parent has no living children")
	assert_eq(db.children_of("p_dead_par_exempt"), ["p_kid_live2"], "dead exempt parent living child before sweep")
	assert_true(db._kids_ix.has("p_dead_par_empty"), "dead-parent bucket present before sweep")

	var dropped: int = db.sweep_dead_kids_index()
	assert_eq(dropped, 1, "1 empty dead-parent bucket dropped")
	assert_false(db._kids_ix.has("p_dead_par_empty"), "empty dead-parent bucket erased from _kids_ix")
	assert_false(db._parent_of.has("p_kid_dead1"), "dead child erased from _parent_of")
	assert_false(db._parent_of.has("p_kid_dead2"), "dead child of exempt parent erased from _parent_of")
	assert_eq(db.children_of("p_dead_par_exempt"), ["p_kid_live2"], "dead exempt parent living child preserved after sweep")
	assert_eq(db.children_of("p_live_par"), ["p_kid_live1"], "living parent child preserved after sweep")

	# WorldDB.player_id() O(1) lifecycle checks.
	assert_eq(db.player_id(), "", "no player initially")
	db.add("people", {"id": "p_hero", "alive": true, "is_player": true, "name": "Hero"})
	assert_eq(db.player_id(), "p_hero", "player_id tracks added player")
	var reloaded := WorldDB.from_dict(db.to_dict(), true)
	assert_eq(reloaded.player_id(), "p_hero", "player_id restored lazily after from_dict")
	reloaded.get_record("people", "p_hero")["alive"] = false
	reloaded.mark_dead("p_hero")
	assert_eq(reloaded.player_id(), "", "player_id cleared on mark_dead")
	var revived: Dictionary = reloaded.get_record("people", "p_hero").duplicate(true)
	revived["alive"] = true
	reloaded.put("people", revived)
	assert_eq(reloaded.player_id(), "p_hero", "player_id restored on put(alive=true)")
	reloaded.remove("people", "p_hero")
	assert_eq(reloaded.player_id(), "", "player_id cleared on remove")


# --- 6. BuildGenerator.on_stage_up in-place native fast path bit-identical parity -----------------

func test_on_stage_up_inplace_native_parity_bit_identical() -> void:
	var gd: GameData = _gd_small(false)
	var tree: DaoDoTree = TestFixtures.tree()
	var db_base := WorldDB.new()
	db_base.put("places", {"id": "l1", "name": "Base Place", "density": 1.2})
	db_base.put("world", {"id": "w_meta", "seed": "parity_seed_77"})
	var gen_base := BuildGenerator.new(gd, tree, db_base)
	gen_base.trait_seed = "parity_seed_77"
	var crng := rng(777)
	var pids: Array = []
	for r_idx in range(4):
		var pid: String = gen_base.create_person(crng, {
			"realm_index": r_idx,
			"stage": 0,
			"location_id": "l1",
		})
		var rec: Dictionary = db_base.get_record("people", pid)
		rec["linh_thach"] = 42.75   # fractional float purse must stay bit-identical
		pids.append(pid)

	var base_dump: Dictionary = db_base.to_dict()
	for upd_pow in [true, false]:
		var db_gd := WorldDB.from_dict(base_dump, true)
		var db_nat := WorldDB.from_dict(base_dump, true)
		var gen_gd := BuildGenerator.new(gd, tree, db_gd)
		var gen_nat := BuildGenerator.new(gd, tree, db_nat)

		for pid in pids:
			var r_gd: Dictionary = db_gd.get_record("people", str(pid))
			var r_nat: Dictionary = db_nat.get_record("people", str(pid))
			r_gd["stage"] = 1
			r_nat["stage"] = 1

			BuildGenerator.force_gdscript_allocator = true
			var res_gd: Dictionary = gen_gd.on_stage_up(str(pid), "parity_seed_77", 100, upd_pow, 0.0)
			BuildGenerator.force_gdscript_allocator = false
			var res_nat: Dictionary = gen_nat.on_stage_up(str(pid), "parity_seed_77", 100, upd_pow, 0.0)

			assert_eq(res_nat, res_gd, "on_stage_up return parity (pid=%s, update_power=%s)" % [str(pid), str(upd_pow)])
			var json_gd: String = JSON.stringify(r_gd, "", true, true)
			var json_nat: String = JSON.stringify(r_nat, "", true, true)
			assert_eq(json_nat, json_gd, "on_stage_up record bit-identical parity (pid=%s, update_power=%s)" % [str(pid), str(upd_pow)])
			assert_eq(float(r_nat.get("linh_thach", 0.0)), 42.75, "fractional linh_thach preserved (pid=%s)" % str(pid))
	BuildGenerator.force_gdscript_allocator = false
