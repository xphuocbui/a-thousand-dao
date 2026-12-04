extends DaoTestSuite
## Story 012 regression & encapsulation suite:
##   1. Static guard asserting 0 external `WorldDB._*` private accesses across `src/` (excluding `world_db.gd`).
##   2. Non-dirtying `peek_record("people", pid)` and pure `peek_purse(pid)` across read-only callers
##      (`BeastKeeper`, `NpcTraits`, `InsectColonyKeeper`, `KarmicRules`, `Ties`, `QuestRules`,
##       `RatingService`, `GameQuery`, `Advisor`) without marking `_s2_dirty`, `_colony_dirty_ids`, or clearing `_purse_dirty`.
##   3. Cold-index (`_tie_on == false`) `ties.gd` / `tie_tick.gd` `rec.pin` clone regression verifying
##      `WorldDB` hook-dirty detection before/after `db.put("ties", ...)`.
##   4. `QuestRules.direct_ties_of()` and `EventContext.build()` parity against dead NPCs and index lookups.
##   5. 24-season seed-101 bit-identical determinism for `ratings=off` and `ratings=on`.

const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")

static var _gd_off: GameData
static var _gd_on: GameData


static func _gd_small(ratings_enabled: bool) -> GameData:
	if not ratings_enabled and _gd_off != null:
		return _gd_off
	if ratings_enabled and _gd_on != null:
		return _gd_on
	var base: GameData = TestFixtures.game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 24
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = ratings_enabled
	rk["season_fight_budget"] = 120
	rk["worldgen_fight_budget"] = 60
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	if ratings_enabled:
		_gd_on = gd
	else:
		_gd_off = gd
	return gd


static func _wire_ticker(gd: GameData, db: WorldDB, ratings_on: bool) -> WorldTicker:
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


static func _collect_gd_files(dir_path: String, out: Array[String]) -> void:
	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var entry: String = da.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full: String = dir_path.path_join(entry)
			if da.current_is_dir():
				_collect_gd_files(full, out)
			elif entry.ends_with(".gd"):
				out.append(full)
		entry = da.get_next()
	da.list_dir_end()


static func _any_s2_dirty(db: WorldDB) -> bool:
	if not db._s2_dirty_queue.is_empty():
		return true
	for b in db._s2_dirty:
		if b != 0:
			return true
	return false


static func _mark_dirty_purse(db: WorldDB, pid: String, buffered_val: float) -> int:
	db.ensure_person_slots()
	var sl: int = int(db.person_slots_view()[pid])
	var pbuf: PackedFloat64Array = db._purse_buf
	pbuf[sl] = buffered_val
	db._purse_buf = pbuf
	var pdirty: PackedByteArray = db._purse_dirty
	pdirty[sl] = 1
	db._purse_dirty = pdirty
	db._any_purse_dirty = true
	return sl


func after_test() -> void:
	_WorldSimBackend.force_gdscript = false


# --- 1. Static guard: zero external WorldDB._* private accesses across src/ ------------------------

func test_static_guard_zero_external_worlddb_private_accesses_ac_wd_encapsulation() -> void:
	var files: Array[String] = []
	_collect_gd_files("res://src", files)
	files.sort()
	assert_true(files.size() > 50, "scanned full res://src tree")

	var rx := RegEx.new()
	var err: int = rx.compile("(?:\\b_?db|world_db)\\._[A-Za-z0-9_]+")
	assert_eq(err, OK, "regex compiles cleanly")

	var hits: Array[String] = []
	for path in files:
		if path == "res://src/gameplay/world/world_db.gd":
			continue
		var f: FileAccess = FileAccess.open(path, FileAccess.READ)
		assert_true(f != null, "readable source file: %s" % path)
		if f == null:
			continue
		var text: String = f.get_as_text()
		var line_no: int = 0
		for line in text.split("\n"):
			line_no += 1
			var matches: Array[RegExMatch] = rx.search_all(line)
			for m in matches:
				hits.append("%s:%d: %s" % [path, line_no, m.get_string()])

	assert_eq(hits.size(), 0, "expected 0 external WorldDB._* accesses under src/, found %d:\n%s" % [hits.size(), "\n".join(hits.slice(0, 30))])


# --- 2. Non-dirtying peek_record("people", pid) + pure peek_purse(pid) ----------------------------

func test_read_only_lookups_and_peek_purse_never_dirty_soa_or_colony_caches() -> void:
	var gd: GameData = _gd_small(true)
	var s := GameSession.new(gd, null, TestFixtures.tree())
	var built: Dictionary = s.new_game(7101, {"mode": "roll", "name": "Ngọc Đọc", "gender": "female", "origin": "tan_tu"})
	assert_true(bool(built.get("ok", false)), "new_game succeeds")

	var db: WorldDB = s.db
	var c: Character = s.player
	var bk := BeastKeeper.new(gd, db)
	var ck := InsectColonyKeeper.new(gd, db)

	# Seed a mount beast owned by the player and a colony so BeastKeeper / InsectColonyKeeper paths exercise real records.
	var mount_id: String = db.add("people", {
		"name": "Thanh Phong Hạc",
		"is_beast": true,
		"alive": true,
		"owner_id": c.id,
		"location_id": c.location_id,
		"realm_index": c.realm_index,
		"stage": 1,
		"loyalty": 90,
		"injured_seasons": 0,
		"is_natal": false,
		"active_in_combat": true,
		"tags": ["mount", "companion"],
		"family_id": "wind_crane",
		"linh_can": {"elements": {"phong": 70.0}, "variants": {}},
	})
	c.beasts.append(mount_id)
	var col: Dictionary = ck.create_procedural_colony(gd, db, c.to_dict(), 0, rng(7102))
	if not col.is_empty():
		c.insect_colonies.append(col)

	# Find a living NPC at the player's location and a sect with a leader.
	var npc_id: String = ""
	for p in db.living_raw():
		if bool(p.get("alive", true)) and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			if str(p.get("location_id", "")) == c.location_id:
				npc_id = str(p.get("id", ""))
				break
	if npc_id == "":
		for p in db.living_raw():
			if bool(p.get("alive", true)) and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
				npc_id = str(p.get("id", ""))
				break
	assert_true(npc_id != "", "precondition: found living NPC")

	var sect_rec: Dictionary = {}
	for sr in db.all("sects"):
		if str(sr.get("leader_id", "")) != "":
			sect_rec = sr
			break
	assert_false(sect_rec.is_empty(), "precondition: found sect with leader")

	# Warm SoA and colony index, then ensure dirty queues start completely empty.
	db.ensure_people_soa({"gd": gd, "player_id": c.id})
	db.living_colony_holders()
	db._s2_dirty.fill(0)
	db._s2_dirty_queue.resize(0)
	db._colony_dirty_ids.clear()
	assert_false(_any_s2_dirty(db), "precondition: _s2_dirty clean")
	assert_true(db._colony_dirty_ids.is_empty(), "precondition: _colony_dirty_ids clean")

	# Snapshot WorldDB before read-only checks.
	var before_json: String = JSON.stringify(db.to_dict(), "", false, true)

	# Set a deferred dirty purse on npc_id and verify peek_purse reads it without clearing _purse_dirty.
	var stale_lt_raw: Variant = db.peek_record("people", npc_id).get("linh_thach", 0.0)
	var stale_lt: float = float(stale_lt_raw)
	var buffered_lt: float = stale_lt + 1234.5
	var npc_sl: int = _mark_dirty_purse(db, npc_id, buffered_lt)
	assert_true(db.has_dirty_purses(), "has_dirty_purses() true after deferred purse write")
	assert_near(db.peek_purse(npc_id), buffered_lt, 1e-9, "peek_purse returns deferred _purse_buf value")
	assert_near(db.peek_purse(""), 0.0, 1e-9, "peek_purse('') returns 0.0")
	assert_near(db.peek_purse("p_unknown_999999"), 0.0, 1e-9, "peek_purse(unknown) returns 0.0")
	assert_true(db.peek_record("people", "p_unknown_999999").is_empty(), "peek_record unknown pid returns {}")
	assert_near(float(db.peek_record("people", npc_id).get("linh_thach", -1.0)), stale_lt, 1e-9, "peek_purse does not mutate record dict")
	assert_eq(int(db.purse_dirty_view()[npc_sl]), 1, "peek_purse preserves _purse_dirty[sl]")

	db._s2_dirty.fill(0)
	db._s2_dirty_queue.resize(0)
	db._colony_dirty_ids.clear()

	# Exercise scoped read-only paths (not delegating into out-of-scope get_record("people") modules).
	var best_m: Dictionary = BeastKeeper.best_mount(c, gd, db)
	assert_eq(str(best_m.get("id", "")), mount_id, "best_mount finds player mount")
	var _fcb: Breakdown = bk.feed_cost_breakdown(c, mount_id)
	var _arc: float = bk.advance_raw_chance(c, mount_id)
	var _ac: Breakdown = bk.advance_chance(c, s.sheet(), mount_id)
	var _op: Array = bk.owned_peek(c)
	assert_eq(_op.size(), 1, "owned_peek returns 1 mount")

	var _lp: Dictionary = NpcTraits.leader_pulls(gd, db, sect_rec)
	if not c.insect_colonies.is_empty():
		var _pr: bool = ck.has_pack_resonance(c, c.insect_colonies[0])

	var _notable: bool = Ties.notable(gd, db, npc_id)
	var _master: String = Ties.master_of(db, npc_id)
	var _dt: Dictionary = QuestRules.direct_ties_of(db, npc_id)
	var _hc: Array = KarmicRules.heir_candidates(gd, db, c.id, "", 9999)

	if s.ratings != null:
		var npc_rec_ro: Dictionary = db.peek_record("people", npc_id)
		var _sig: String = s.ratings.build_sig(npc_rec_ro)
		var _pk: Dictionary = s.ratings.peek_person(npc_rec_ro)

	var _gq_r: Dictionary = GameQuery.relationships(s)
	var _gq_m: Dictionary = GameQuery._beasts_mount_view(gd, db, c)
	var _gq_sect: Dictionary = GameQuery.sect(s, str(sect_rec.get("id", "")))
	var _adv_u: Dictionary = Advisor.companion_seasonal_upkeep(s)

	# Assert zero dirtying across SoA, colony cache, and purse_dirty.
	assert_false(_any_s2_dirty(db), "scoped read-only paths must leave _s2_dirty empty")
	assert_true(db._colony_dirty_ids.is_empty(), "scoped read-only paths must leave _colony_dirty_ids empty")
	assert_eq(int(db.purse_dirty_view()[npc_sl]), 1, "read-only paths must not clear _purse_dirty")
	assert_true(db.has_dirty_purses(), "has_dirty_purses remains true until explicit sync/flush")

	# GameQuery.person_verbs reads live deferred purse via peek_purse without clearing _purse_dirty.
	var pv: Dictionary = GameQuery.person_verbs(s, npc_id)
	assert_eq(int(pv.get("npc_stones", -1)), int(floorf(buffered_lt)), "GameQuery.person_verbs reads live deferred purse via peek_purse")
	assert_eq(int(db.purse_dirty_view()[npc_sl]), 1, "GameQuery.person_verbs must not clear _purse_dirty")

	# Verify sync_and_get_purse() flushes the single slot cleanly and matches peek_purse().
	var synced_lt: float = db.sync_and_get_purse(npc_id)
	assert_near(synced_lt, buffered_lt, 1e-9, "sync_and_get_purse matches peek_purse")
	assert_eq(int(db.purse_dirty_view()[npc_sl]), 0, "sync_and_get_purse clears _purse_dirty[sl]")
	assert_near(float(db.peek_record("people", npc_id).get("linh_thach", -1.0)), buffered_lt, 1e-9, "sync_and_get_purse updates record dict")

	# Restore npc_id purse to stale_lt_raw and verify world dict matches before_json.
	db.get_record("people", npc_id)["linh_thach"] = stale_lt_raw
	var after_json: String = JSON.stringify(db.to_dict(), "", false, true)
	assert_true(after_json == before_json, "read-only lookups leave WorldDB state identical")
	s.shutdown()


# --- 3. Cold-index rec.pin clone regression (ties.gd & tie_tick.gd) -------------------------------

func test_cold_index_tie_pin_clone_marks_hook_dirty_without_in_place_mutation() -> void:
	var gd: GameData = _gd_small(false)

	# (a) Cold-index db.put("ties", ...) adding a hook pin on a tie initially missing "pin".
	var src_db := WorldDB.new()
	src_db.put("people", {"id": "p1", "name": "Alpha", "alive": true, "realm_index": 3, "stage": 0})
	src_db.put("people", {"id": "p2", "name": "Beta", "alive": true, "realm_index": 1, "stage": 0})
	var tid: String = src_db.add("ties", {"a": "p1", "b": "p2", "soft": {"kind": "friend", "s": 100.0, "set": 1}})
	var cold_db: WorldDB = WorldDB.from_dict(src_db.to_dict(), true)
	assert_false(cold_db.is_tie_index_ready(), "precondition: cold tie index (_tie_on == false)")

	var old_rec: Dictionary = cold_db.peek_record("ties", tid)
	var updated: Dictionary = old_rec.duplicate(false)
	var new_pin: Dictionary = (old_rec.get("pin", {}) as Dictionary).duplicate(false)
	new_pin["dao_lu"] = true
	updated["pin"] = new_pin
	cold_db.put("ties", updated)
	assert_false(old_rec.has("pin"), "original record missing 'pin' was never mutated in place")
	var dirty_add: Array = cold_db.take_hook_dirty()
	dirty_add.sort()
	assert_eq(dirty_add, ["p1", "p2"], "cold-index pin add marks both endpoints hook_dirty")

	# (b) Cold-index unpin via cloned pin dict marks both endpoints hook_dirty and leaves old_pin intact.
	var cold_db2: WorldDB = WorldDB.from_dict(cold_db.to_dict(), true)
	assert_false(cold_db2.is_tie_index_ready(), "precondition: second db starts with cold tie index")
	var rec_pinned: Dictionary = cold_db2.peek_record("ties", tid)
	var orig_pin_ref: Dictionary = rec_pinned["pin"] as Dictionary
	var upd2: Dictionary = rec_pinned.duplicate(false)
	var new_pin2: Dictionary = orig_pin_ref.duplicate(false)
	new_pin2.erase("dao_lu")
	upd2["pin"] = new_pin2
	cold_db2.put("ties", upd2)
	assert_true(orig_pin_ref.has("dao_lu"), "original rec.pin dictionary was not mutated in place before db.put")
	var dirty_rm: Array = cold_db2.take_hook_dirty()
	dirty_rm.sort()
	assert_eq(dirty_rm, ["p1", "p2"], "cold-index pin erase marks both endpoints hook_dirty")

	# (c) Ties.add_pinned + TieTick._betray also preserve original rec.pin and mark hook_dirty.
	var db3 := WorldDB.new()
	db3.put("people", {"id": "p1", "name": "Alpha", "alive": true, "realm_index": 3, "stage": 0})
	db3.put("people", {"id": "p2", "name": "Beta", "alive": true, "realm_index": 1, "stage": 0})
	var t_res: Dictionary = Ties.add_pinned(gd, db3, "p1", "p2", "dao_lu", 2, true)
	assert_true(bool(t_res.get("ok", false)), "Ties.add_pinned succeeds")
	var d3_add: Array = db3.take_hook_dirty()
	d3_add.sort()
	assert_eq(d3_add, ["p1", "p2"], "Ties.add_pinned marks hook_dirty")

	var live_tie: Dictionary = db3.tie_between("p1", "p2")
	var pre_betray_pin: Dictionary = live_tie["pin"] as Dictionary
	var touched: Dictionary = {}
	TieTick._betray(gd, db3, {"betrayed": "p1", "betrayer": "p2"}, 3, touched)
	assert_true(pre_betray_pin.has("dao_lu"), "TieTick._betray cloned rec.pin instead of mutating pre_betray_pin in place")
	assert_false(Dictionary(db3.tie_between("p1", "p2").get("pin", {})).has("dao_lu"), "betrayal clears dao_lu pin in db")
	var d3_betray: Array = db3.take_hook_dirty()
	d3_betray.sort()
	assert_eq(d3_betray, ["p1", "p2"], "TieTick._betray marks both endpoints hook_dirty")


# --- 4. QuestRules.direct_ties_of() and EventContext.build() parity -------------------------------

func test_quest_rules_direct_ties_of_and_event_context_parity_with_dead_npcs() -> void:
	var gd: GameData = _gd_small(false)
	var db := WorldDB.new()
	db.put("places", {"id": "loc1", "name": "Thanh Sơn", "region_id": "reg1", "type": "city", "density": 1.2, "danger": 1})
	db.put("regions", {"id": "reg1", "name": "Đông Vực"})
	db.put("sects", {"id": "sec1", "name": "Thanh Vân Tông", "status": "active", "leader_id": "p_head", "members": ["p_root", "p_head", "p_mate_ok", "p_mate_dead", "p_mate_min"]})
	db.put("sects", {"id": "sec_empty", "name": "Tán Tu Hội", "status": "active", "leader_id": "", "members": []})

	# Living and dead NPCs for QuestRules.direct_ties_of & EventContext.build.
	db.put("people", {"id": "p_root", "name": "Root", "alive": true, "is_player": true, "location_id": "loc1", "sect_id": "sec1", "master_id": "p_master_tie", "realm_index": 1, "stage": 0, "linh_can": {"elements": {"kim": 60}, "variants": {}}, "thien_phu": {"khi_van": 50}})
	db.put("people", {"id": "p_master_tie", "name": "Master", "alive": true, "location_id": "loc1", "sect_id": "sec1", "realm_index": 3, "stage": 0})
	db.put("people", {"id": "p_head", "name": "Head", "alive": true, "location_id": "loc1", "sect_id": "sec1", "realm_index": 4, "stage": 0})
	db.put("people", {"id": "p_disc_tie", "name": "Disciple Tie", "alive": true, "location_id": "loc1", "sect_id": "sec1", "realm_index": 0, "stage": 1})
	db.put("people", {"id": "p_disc_inh", "name": "Disciple Inh", "alive": true, "location_id": "loc1", "sect_id": "sec1", "master_id": "p_root", "realm_index": 0, "stage": 2})
	db.put("people", {"id": "p_disc_dead", "name": "Dead Disciple", "alive": false, "location_id": "loc1", "sect_id": "sec1", "master_id": "p_root", "realm_index": 0, "stage": 0})
	db.put("people", {"id": "p_mate_ok", "name": "Mate OK", "alive": true, "location_id": "loc1", "sect_id": "sec1", "realm_index": 1, "stage": 0})
	db.put("people", {"id": "p_mate_dead", "name": "Dead Stub", "alive": false, "location_id": "loc1", "sect_id": "sec1"})
	db.put("people", {"id": "p_mate_min", "name": "Minimal Record", "alive": true, "sect_id": "sec1"})   # intentionally missing optional keys
	db.put("people", {"id": "p_lone", "name": "Lone", "alive": true, "location_id": "loc1", "sect_id": "sec_empty", "realm_index": 0, "stage": 0, "linh_can": {"elements": {"moc": 50}, "variants": {}}, "thien_phu": {"khi_van": 50}})

	db.add("ties", {"a": "p_master_tie", "b": "p_root", "pin": {"su_do": "p_master_tie"}})
	db.add("ties", {"a": "p_root", "b": "p_disc_tie", "pin": {"su_do": "p_root"}})
	db.add("ties", {"a": "p_root", "b": "p_disc_dead", "pin": {"su_do": "p_root"}})

	db.ensure_people_soa({"gd": gd, "player_id": "p_root"})
	db._s2_dirty.fill(0)
	db._s2_dirty_queue.resize(0)

	var dt_root: Dictionary = QuestRules.direct_ties_of(db, "p_root")
	assert_eq(str(dt_root.get("master", "")), "p_master_tie", "direct_ties_of resolves living master")
	assert_eq(Array(dt_root.get("disciples", [])), ["p_disc_inh", "p_disc_tie"], "direct_ties_of merges ties + inheritance_index and excludes dead disciple")
	assert_eq(str(dt_root.get("sect_head", "")), "p_head", "direct_ties_of resolves living sect_head")

	var dt_lone: Dictionary = QuestRules.direct_ties_of(db, "p_lone")
	assert_eq(str(dt_lone.get("master", "")), "", "zero-tie person has empty master")
	assert_eq(Array(dt_lone.get("disciples", [])), [], "zero-tie person has empty disciples")
	assert_eq(str(dt_lone.get("sect_head", "")), "", "sect without leader yields empty sect_head")

	# EventContext.build parity: excludes dead NPCs & player, handles missing optional keys & empty sect members.
	var c_root := Character.from_dict(db.peek_record("people", "p_root").duplicate(true))
	var ctx_root: Dictionary = EventContext.build(c_root, gd, db, null, 1200, 0, "vi")
	var here_ids: Array = Array(ctx_root.get("npcs_here", [])).map(func(x): return str(x.get("id", "")))
	var mate_ids: Array = Array(ctx_root.get("sect_mates", [])).map(func(x): return str(x.get("id", "")))
	assert_false(here_ids.has("p_root"), "npcs_here excludes player")
	assert_false(here_ids.has("p_disc_dead"), "npcs_here excludes dead disciple")
	assert_false(here_ids.has("p_mate_dead"), "npcs_here excludes dead stub")
	assert_false(mate_ids.has("p_mate_dead"), "sect_mates excludes dead stub")
	assert_false(mate_ids.has("p_root"), "sect_mates excludes player")
	assert_true(mate_ids.has("p_mate_ok") or mate_ids.has("p_mate_min") or mate_ids.has("p_head"), "sect_mates includes living sect mates")

	var c_lone := Character.from_dict(db.peek_record("people", "p_lone").duplicate(true))
	var ctx_lone: Dictionary = EventContext.build(c_lone, gd, db, null, 1200, 0, "vi")
	assert_eq(Array(ctx_lone.get("sect_mates", [])), [], "sect with empty members produces empty sect_mates cleanly")
	assert_false(_any_s2_dirty(db), "QuestRules.direct_ties_of and EventContext.build leave _s2_dirty clean")


# --- 5. 24-season seed-101 determinism (ratings=off & ratings=on) ---------------------------------

func test_24_season_seed_101_determinism_ratings_off_and_on() -> void:
	for ratings_on in [false, true]:
		var gd: GameData = _gd_small(ratings_on)
		var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))

		var r1 := rng(101)
		var b1 := WorldBuilder.new(gd, TestFixtures.tree())
		var db1: WorldDB = b1.generate(r1, "101")
		var t1: WorldTicker = _wire_ticker(gd, db1, ratings_on)
		var res1: Dictionary = _tick_n(t1, r1, b1.current_year, 0, 24, spy)
		var json1: String = JSON.stringify(db1.to_dict(), "", true, true)

		var r2 := rng(101)
		var b2 := WorldBuilder.new(gd, TestFixtures.tree())
		var db2: WorldDB = b2.generate(r2, "101")
		var t2: WorldTicker = _wire_ticker(gd, db2, ratings_on)
		var res2: Dictionary = _tick_n(t2, r2, b2.current_year, 0, 24, spy)
		var json2: String = JSON.stringify(db2.to_dict(), "", true, true)

		assert_eq(res1.news_count, res2.news_count, "24-season seed-101 news count identical (ratings=%s)" % str(ratings_on))
		assert_eq(json1.hash(), json2.hash(), "24-season seed-101 WorldDB hash bit-identical (ratings=%s)" % str(ratings_on))
		assert_true(json1 == json2, "24-season seed-101 WorldDB JSON bit-identical (ratings=%s)" % str(ratings_on))
