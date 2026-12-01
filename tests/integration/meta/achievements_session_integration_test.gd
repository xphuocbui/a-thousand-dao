extends DaoTestSuite
## M2 Achievements Story 003 (`m2-ach-003`) — AC-1 & AC-2 Integration Suite:
## - AC-1: `GameSession._init(..., achievements_inst)` injection (`Achievements`, `AchievementStore`,
##   or `null` zero-disk-write default), `run()` & lifecycle (`new_game`, `load_dict`, `succeed_heir`,
##   `succeed_rebirth`) returning `newly_earned_achievements` + `{"kind": "achievement"}` in `_events`,
##   OS-entropy `playthrough_id` same-seed independence, zero `session.rng` draws, zero `WorldTicker` per-NPC work.
## - AC-2: Durable `Character` (`breakthrough_ages`, `hoa_than_root_tier`, `ever_joined_sect`, `player_milestones`)
##   & `GameSession` (`continue_generation`, `fated_continue_generation`, flat `heir_baselines`) fields,
##   `SAVE_VERSION = 3` JSON-normalized round-trip equality, `cheated` persistence across Continue
##   `succeed_heir()` / `succeed_rebirth()`, Turn-0 accomplished Continue heir `0` pops + post-succession unlocks,
##   legacy save defaults, and S11 `WorldDB.prune_events()` immunity.

const _Achievements := preload("res://src/gameplay/meta/achievements.gd")
const _AchievementStore := preload("res://src/gameplay/meta/achievement_store.gd")

const _BASE_SPEC: Dictionary = {"mode": "roll", "name": "Lâm Sơ", "gender": "male", "origin": "tan_tu", "playthrough_mode": "continue"}
static var _gd_rated_cache: GameData = null

var _tmp_dir: String = ""
var _seq: int = 0
var _sessions_to_shutdown: Array[GameSession] = []


func before_test() -> void:
	_seq += 1
	_tmp_dir = "user://m2_ach003_sess_%d_%d" % [OS.get_process_id(), _seq]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_tmp_dir))
	_sessions_to_shutdown = []


func after_test() -> void:
	for s in _sessions_to_shutdown:
		if s != null:
			s.shutdown()
	_sessions_to_shutdown = []
	if _tmp_dir != "":
		_remove_tree(ProjectSettings.globalize_path(_tmp_dir))
	_tmp_dir = ""


static func _remove_tree(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	for sub in DirAccess.get_directories_at(abs_dir):
		_remove_tree(abs_dir.path_join(sub))
	for f in DirAccess.get_files_at(abs_dir):
		DirAccess.remove_absolute(abs_dir.path_join(f))
	DirAccess.remove_absolute(abs_dir)


func _tmp_file(name: String) -> String:
	return _tmp_dir.path_join(name)


func _track(s: GameSession) -> GameSession:
	_sessions_to_shutdown.append(s)
	return s


func _make_llm(gd: GameData) -> LlmService:
	var llm := LlmService.new(gd)
	llm.enabled = false
	return llm


static func _rated_gd() -> GameData:
	if _gd_rated_cache == null:
		var base := game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = true
		files_copy["combat_rankings"] = rk
		var gd := GameData.new()
		gd.setup(DataRegistry.from_files(files_copy))
		gd.freeze()
		_gd_rated_cache = gd
	return _gd_rated_cache


func _load_fresh_session(ach_inst: Variant = null, codex_inst: Variant = null, gd_override: GameData = null) -> GameSession:
	if gd_override == null:
		return _track(TestFixtures.cached_session(4242, _BASE_SPEC, null, null, codex_inst, ach_inst))
	var s_src := TestFixtures.cached_session(4242, _BASE_SPEC)
	var snap: Dictionary = s_src.to_dict()
	s_src.shutdown()
	var s := _track(GameSession.new(gd_override, _make_llm(gd_override), TestFixtures.tree(), codex_inst, ach_inst))
	s.ratings_background = false
	var res: Dictionary = s.load_dict(snap)
	assert_bool(bool(res.get("ok", false))).is_true()
	return s


static func _normalize_json(v: Variant) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in (v as Dictionary).keys():
				out[str(k)] = _normalize_json((v as Dictionary)[k])
			return out
		TYPE_ARRAY:
			var arr: Array = []
			for item in (v as Array):
				arr.append(_normalize_json(item))
			return arr
		TYPE_INT:
			return float(v)
		_:
			return v


static func _ids(list: Array) -> Array:
	return list.map(func(a): return str(a.get("id", "")))


# --- AC-1: Injection, Payloads, Events, OS-Entropy playthrough_id, Zero RNG & Zero Per-NPC ---

func test_ac1_injection_modes_and_zero_disk_write_default() -> void:
	var gd: GameData = game_data()
	var s_default := _track(GameSession.new(gd, _make_llm(gd), TestFixtures.tree()))
	assert_that(s_default.achievement_store).is_not_null()
	assert_that(s_default.achievements).is_not_null()
	assert_str(s_default.achievement_store.path).is_equal("")
	assert_bool(s_default.achievements.store == s_default.achievement_store).is_true()

	var store_path: String = _tmp_file("injected_store.json")
	var store := _AchievementStore.new(store_path)
	var s_store := _track(GameSession.new(gd, _make_llm(gd), TestFixtures.tree(), null, store))
	assert_bool(s_store.achievement_store == store).is_true()
	assert_bool(s_store.achievements.store == store).is_true()

	var book_path: String = _tmp_file("injected_book.json")
	var book := _Achievements.new(gd, _AchievementStore.new(book_path))
	var s_book := _track(GameSession.new(gd, _make_llm(gd), TestFixtures.tree(), null, book))
	assert_bool(s_book.achievements == book).is_true()
	assert_bool(s_book.achievement_store == book.store).is_true()


func test_ac1_run_and_lifecycle_payloads_events_zero_rng_and_zero_ticker_overhead() -> void:
	var gd: GameData = game_data()
	var store_path: String = _tmp_file("session_wiring.json")
	var store := _AchievementStore.new(store_path)
	var s := _load_fresh_session(store)

	# 1. Qualifying action via run() emits newly_earned_achievements + {"kind": "achievement"} event,
	# persists atomically to injected store, and consumes 0 session.rng draws.
	s.player.skills["dan_dao"] = {"level": 6, "xp": 0.0}
	var rng_seed_before: int = s.rng.seed
	var rng_state_before: int = s.rng.state
	var run_out: Dictionary = s.run(func() -> Dictionary:
		return {"ok": true, "lines": ["checked"]}
	)
	assert_int(s.rng.seed).is_equal(rng_seed_before)
	assert_int(s.rng.state).is_equal(rng_state_before)
	assert_bool(run_out.has("newly_earned_achievements")).is_true()
	var earned: Array = Array(run_out.get("newly_earned_achievements", []))
	assert_bool(_ids(earned).has("dan_su")).is_true()

	var summary: Dictionary = {}
	for entry in earned:
		if str(entry.get("id", "")) == "dan_su":
			summary = entry
			break
	for req_k in ["id", "name", "desc", "category", "one_life", "requires_tribulation", "life", "year", "age"]:
		assert_bool(summary.has(req_k)).override_failure_message("Summary missing key '%s'" % req_k).is_true()
	assert_str(str(summary.category)).is_equal("crafts_abode")
	assert_str(str(summary.life)).is_equal(s.player.name)
	assert_int(int(summary.year)).is_equal(s.year)
	assert_int(int(summary.age)).is_equal(int(s.player.age))

	var ach_events: Array = Array(run_out.get("events", [])).filter(func(e): return e is Dictionary and str(e.get("kind", "")) == "achievement")
	assert_int(ach_events.size()).is_equal(earned.size())
	assert_str(str(Dictionary(ach_events[0].get("achievement", {})).get("id", ""))).is_equal("dan_su")

	var reloaded_store := _AchievementStore.new(store_path)
	assert_bool(reloaded_store.has("dan_su")).is_true()

	# 2. load_dict() calls _check_achievements() and returns newly_earned_achievements.
	s.player.skills["phu_luc"] = {"level": 5, "xp": 0.0}
	s.sync_player()
	var dump: Dictionary = s.to_dict()
	var fresh_store := _AchievementStore.new(_tmp_file("load_check.json"))
	var s2 := _track(GameSession.new(gd, _make_llm(gd), TestFixtures.tree(), null, fresh_store))
	s2.ratings_background = false
	var load_out: Dictionary = s2.load_dict(dump)
	assert_bool(bool(load_out.get("ok", false))).is_true()
	assert_bool(load_out.has("newly_earned_achievements")).is_true()
	assert_bool(_ids(Array(load_out.get("newly_earned_achievements", []))).has("phu_su")).is_true()

	# 3. Direct WorldTicker.tick() performs 0 per-NPC achievement evaluation / 0 store writes.
	var tick_store := _AchievementStore.new(_tmp_file("tick_zero.json"))
	var s3 := _load_fresh_session(tick_store)
	# Give a living NPC realm_index == 4 and max craft skills.
	for rec in s3.db.living():
		if not bool(rec.get("is_player", false)) and not bool(rec.get("is_beast", false)):
			rec["realm_index"] = 4
			rec["skills"] = {"dan_dao": {"level": 9, "xp": 0.0}}
			s3.db.put("people", rec)
			break
	s3.ticker.tick(s3.rng, s3.year, s3.season)
	assert_int(tick_store.earned.size()).is_equal(0)


func test_ac1_os_entropy_playthrough_id_same_seed_independence_and_zero_rng_draws() -> void:
	var gd: GameData = game_data()
	var codex_store := CodexStore.new("")
	var spec := {"mode": "roll", "name": "Song Sinh", "gender": "male", "origin": "tan_tu", "playthrough_mode": "one_life"}

	var s1 := _track(GameSession.new(gd, _make_llm(gd), TestFixtures.tree(), codex_store, _AchievementStore.new("")))
	s1.ratings_background = false
	var ng1: Dictionary = s1.new_game(42, spec)
	assert_bool(bool(ng1.get("ok", false))).is_true()
	assert_bool(ng1.has("newly_earned_achievements")).is_true()

	var s2 := _track(GameSession.new(gd, _make_llm(gd), TestFixtures.tree(), codex_store, _AchievementStore.new("")))
	s2.ratings_background = false
	var ng2: Dictionary = s2.new_game(42, spec)
	assert_bool(bool(ng2.get("ok", false))).is_true()
	assert_bool(ng2.has("newly_earned_achievements")).is_true()

	assert_str(s1.playthrough_id).is_not_empty()
	assert_str(s2.playthrough_id).is_not_empty()
	assert_str(s1.playthrough_id).is_not_equal(s2.playthrough_id)
	assert_int(s1.rng.seed).is_equal(s2.rng.seed)
	assert_int(s1.rng.state).is_equal(s2.rng.state)

	var pre_death_s1: Dictionary = s1.to_dict()
	var pre_death_s2: Dictionary = s2.to_dict()

	# Kill Run 1 so codex_store logs Run 1's playthrough_id as dead.
	s1._end_life("Test death", "", "test")
	assert_bool(codex_store.has_life_for_playthrough(s1.playthrough_id)).is_true()
	assert_bool(codex_store.has_life_for_playthrough(s2.playthrough_id)).is_false()

	# Reloading Run 2 must NOT taint Run 2; reloading Run 1 MUST latch death_reloaded = true.
	var r2 := _track(GameSession.new(gd, _make_llm(gd), TestFixtures.tree(), codex_store, _AchievementStore.new("")))
	r2.ratings_background = false
	assert_bool(bool(r2.load_dict(pre_death_s2).get("ok", false))).is_true()
	assert_bool(r2.death_reloaded).is_false()

	var r1 := _track(GameSession.new(gd, _make_llm(gd), TestFixtures.tree(), codex_store, _AchievementStore.new("")))
	r1.ratings_background = false
	assert_bool(bool(r1.load_dict(pre_death_s1).get("ok", false))).is_true()
	assert_bool(r1.death_reloaded).is_true()


# --- AC-2: Cheated Persistence, Continue Heir Baselines, SAVE_VERSION = 3, Legacy & S11 ---

func test_ac2_cheated_persists_across_continue_succeed_heir_and_succeed_rebirth() -> void:
	var store := _AchievementStore.new(_tmp_file("cheated_persist.json"))
	var s := _load_fresh_session(store)
	s.playthrough_mode = KarmicRules.MODE_CONTINUE
	s.cheated = true
	s.karma = 500
	# Create a disciple heir at realm 0.
	var heir_id: String = _make_disciple_heir(s, 0)
	s._end_life("Test death", "", "test")
	assert_str(s.playthrough_status).is_equal(KarmicRules.STATUS_SUCCESSION)

	var h_out: Dictionary = s.succeed_heir(heir_id)
	assert_bool(bool(h_out.get("ok", false))).is_true()
	assert_bool(h_out.has("newly_earned_achievements")).is_true()
	assert_bool(s.cheated).is_true()
	assert_int(Array(h_out.get("newly_earned_achievements", [])).size()).is_equal(0)

	# Even advancing after succession yields 0 unlocks because cheated persisted.
	s.player.realm_index = 2
	s.player.breakthrough_ages[2] = float(s.player.age)
	var after_heir: Dictionary = s.run(func() -> Dictionary: return {"ok": true, "lines": []})
	assert_int(Array(after_heir.get("newly_earned_achievements", [])).size()).is_equal(0)

	# Die again and succeed via rebirth -> cheated MUST still persist true.
	s._end_life("Test death 2", "", "test")
	var rb_out: Dictionary = s.succeed_rebirth({"origin": "tan_tu", "birth_mode": "thien_dinh", "name": "Tái Sinh"})
	assert_bool(bool(rb_out.get("ok", false))).is_true()
	assert_bool(rb_out.has("newly_earned_achievements")).is_true()
	assert_bool(s.cheated).is_true()
	assert_int(Array(rb_out.get("newly_earned_achievements", [])).size()).is_equal(0)
	assert_int(store.earned.size()).is_equal(0)


func test_ac2_continue_heir_turn_zero_zero_pops_save_v3_round_trip_and_post_succession_unlocks() -> void:
	var gd_rated: GameData = _rated_gd()

	var store := _AchievementStore.new(_tmp_file("heir_anti_exploit.json"))
	var s := _load_fresh_session(store, null, gd_rated)
	s.playthrough_mode = KarmicRules.MODE_CONTINUE
	s.karma = 1000

	# Create an accomplished Nascent Soul (r == 3) NPC heir who already meets many thresholds.
	var heir_id: String = _make_disciple_heir(s, 3)
	var hrec: Dictionary = s.db.get_record("people", heir_id)
	hrec["age"] = 310.0
	hrec["skills"] = {"dan_dao": {"level": 6, "xp": 0.0}, "luyen_khi": {"level": 3, "xp": 0.0}}
	hrec["formations"] = {"tu_linh": 5}
	hrec["linh_can"] = {"elements": {"hoa": 80.0, "moc": 75.0}, "variants": {"loi": 70.0, "bang": 65.0}, "rolled": ["loi", "bang"], "declined": []}
	# Give heir 105 Dao Do nodes (including any keystone).
	var node_ids: Array = []
	for raw_n in s.tree.nodes.values():
		node_ids.append(int(raw_n.id))
		if node_ids.size() >= 105:
			break
	hrec["tree_nodes"] = node_ids
	# Give heir 1 living beast.
	var beast_id: String = s.db.add("people", {
		"id": "", "name": "Hỏa Hổ", "is_beast": true, "alive": true, "age": 20.0,
		"realm_index": 2, "stage": 0, "owner_id": heir_id, "loyalty": 80,
		"location_id": str(hrec.location_id), "home_id": str(hrec.home_id),
	})
	hrec["beasts"] = [beast_id]
	# Give heir a Grade-5 "claimed" Cave Abode.
	var abode_place_id: String = s.db.add("places", {
		"id": "", "name": "Ngũ Giai Động Phủ", "type": "mountain", "region_id": "r1",
		"owner_id": heir_id,
		"qi": {"shares": {"hoa": 1.0}, "variants": {}, "land_density": 3.0, "abode": {"owner": heir_id, "grade": 5, "state": "claimed", "unpaid": 0, "pending": 0, "order": [], "dormant": []}},
	})
	hrec["home_id"] = abode_place_id
	hrec["location_id"] = abode_place_id
	s.db.put("people", hrec)
	# Put heir at Rank #1 (RATED) on Van Dinh Bang using RatingService.ensure() so all canonical fields exist.
	var rrec: Dictionary = s.ratings.ensure(Character.from_dict(hrec))
	rrec["realm"] = 3
	rrec["base"] = 99999.0
	rrec["offset"] = 0.0
	rrec["n"] = 12
	rrec["state"] = RatingService.RATED
	rrec["sig"] = s.ratings.build_sig(hrec)
	rrec["version"] = str(s.ratings._knobs.get("data_version", ""))
	s.db.put(RatingService.TABLE, rrec)

	s._end_life("Test death for heir", "", "test")
	var h_out: Dictionary = s.succeed_heir(heir_id)
	assert_bool(bool(h_out.get("ok", false))).is_true()

	# Turn-0 check: ZERO pops for every inherited feat!
	assert_int(Array(h_out.get("newly_earned_achievements", [])).size()).is_equal(0)
	assert_int(store.earned.size()).is_equal(0)
	assert_bool(s.is_heir_life).is_true()
	assert_int(s.start_realm_this_life).is_equal(3)
	assert_int(s.continue_generation).is_equal(2)
	assert_int(s.fated_continue_generation).is_equal(2)

	# Verify flat heir_baselines captured all canonical keys cleanly.
	assert_int(int(s.heir_baselines.get("skill:dan_dao", 0))).is_equal(6)
	assert_int(int(s.heir_baselines.get("skill:luyen_khi", 0))).is_equal(3)
	assert_int(int(s.heir_baselines.get("max_formation_level", 0))).is_equal(5)
	assert_int(int(s.heir_baselines.get("beasts", 0))).is_equal(1)
	assert_int(int(s.heir_baselines.get("variants", 0))).is_equal(2)
	assert_float(float(s.heir_baselines.get("age", 0.0))).is_equal_approx(310.0, 0.01)
	assert_int(int(s.heir_baselines.get("dao_do_nodes", 0))).is_equal(node_ids.size())
	assert_int(int(s.heir_baselines.get("abode_grade", 0))).is_equal(5)
	assert_int(int(s.heir_baselines.get("van_dinh_rank", 0))).is_greater_equal(1)

	# Verify SAVE_VERSION = 3 JSON-normalized round-trip equality of all new durable fields.
	s.player.breakthrough_ages[3] = 280.5
	s.player.hoa_than_root_tier = 2
	s.player.ever_joined_sect = true
	s.player.player_milestones["custom_test_flag"] = true
	s.sync_player()
	var dump1: Dictionary = s.to_dict()
	assert_int(int(dump1.get("version", 0))).is_equal(GameSession.SAVE_VERSION)
	assert_int(GameSession.SAVE_VERSION).is_equal(3)

	var json_text: String = JSON.stringify(dump1)
	var parsed: Variant = JSON.parse_string(json_text)
	assert_bool(parsed is Dictionary).is_true()
	var s_reloaded := _track(GameSession.new(gd_rated, _make_llm(gd_rated), TestFixtures.tree(), null, store))
	s_reloaded.ratings_background = false
	var lres: Dictionary = s_reloaded.load_dict(parsed as Dictionary)
	assert_bool(bool(lres.get("ok", false))).is_true()
	var dump2: Dictionary = s_reloaded.to_dict()

	assert_that(_normalize_json(dump2["heir_baselines"])).is_equal(_normalize_json(dump1["heir_baselines"]))
	assert_int(int(dump2["continue_generation"])).is_equal(int(dump1["continue_generation"]))
	assert_int(int(dump2["fated_continue_generation"])).is_equal(int(dump1["fated_continue_generation"]))
	assert_that(_normalize_json(s_reloaded.player.breakthrough_ages)).is_equal(_normalize_json(s.player.breakthrough_ages))
	assert_bool(s_reloaded.player.breakthrough_ages.has(3)).is_true()
	assert_int(s_reloaded.player.hoa_than_root_tier).is_equal(2)
	assert_bool(s_reloaded.player.ever_joined_sect).is_true()
	assert_bool(bool(s_reloaded.player.player_milestones.get("custom_test_flag", false))).is_true()

	# Now perform genuine post-succession player-earned feats on s_reloaded (reset test flags first):
	s_reloaded.player.breakthrough_ages.erase(3)
	s_reloaded.player.hoa_than_root_tier = 0
	# (a) Raise luyen_khi 3 -> 5 (was below 5 in heir_baselines)
	s_reloaded.player.skills["luyen_khi"] = {"level": 5, "xp": 0.0}
	# (b) Tame/hatch a new beast while player-controlled (sets player_milestones["beasts"])
	s_reloaded._record_milestone("beasts")
	# (c) Break through to hoa_than (r == 4 > start_realm_this_life == 3)
	s_reloaded.player.realm_index = 4
	s_reloaded._on_breakthrough_succeeded()
	s_reloaded.sync_player()
	# (d) Complete a player-controlled seasonal rating batch while RATED at Rank #1 (sets player_milestones["van_dinh_rank"])
	var pdict_rel: Dictionary = s_reloaded.player.to_dict()
	var rrec2: Dictionary = s_reloaded.ratings.ensure(s_reloaded.player)
	rrec2["realm"] = 4
	rrec2["base"] = 99999.0
	rrec2["offset"] = 0.0
	rrec2["n"] = 15
	rrec2["state"] = RatingService.RATED
	rrec2["sig"] = s_reloaded.ratings.build_sig(pdict_rel)
	rrec2["version"] = str(s_reloaded.ratings._knobs.get("data_version", ""))
	s_reloaded.db.put(RatingService.TABLE, rrec2)
	var sb := SeasonBatch.new(s_reloaded.ratings)
	sb.season = s_reloaded.season_index()
	sb.ran = true
	s_reloaded._apply_batch(sb)
	var post_out: Dictionary = s_reloaded.run(func() -> Dictionary: return {"ok": true, "lines": []})
	var earned_ids: Array = _ids(Array(post_out.get("newly_earned_achievements", [])))
	assert_bool(earned_ids.has("luyen_khi_su")).is_true()
	assert_bool(earned_ids.has("ngu_thu")).is_true()
	assert_bool(earned_ids.has("van_dinh_de_nhat")).is_true()
	assert_bool(earned_ids.has("van_dinh_thap_cuong")).is_true()
	assert_bool(earned_ids.has("hoa_than")).is_true()
	# Inherited-only feats that were NOT progressed remain locked!
	assert_bool(store.has("dan_su")).is_false()
	assert_bool(store.has("truong_tho")).is_false()
	assert_bool(store.has("tran_dao")).is_false()
	assert_bool(store.has("thien_phu_ngu_giai")).is_false()


func test_ac2_legacy_save_defaults_and_s11_pruning_immunity() -> void:
	var gd: GameData = game_data()
	var s_src := TestFixtures.cached_session(4242, _BASE_SPEC)
	var dump: Dictionary = s_src.to_dict()
	s_src.shutdown()
	# Strip all new Phase-B1/B2 keys to simulate a legacy SAVE_VERSION = 3 save.
	dump.erase("continue_generation")
	dump.erase("fated_continue_generation")
	dump.erase("heir_baselines")
	var pid: String = str(dump["player_id"])
	var prec: Dictionary = dump["db"]["tables"]["people"][pid]
	prec.erase("breakthrough_ages")
	prec.erase("hoa_than_root_tier")
	prec.erase("ever_joined_sect")
	prec.erase("player_milestones")

	var store := _AchievementStore.new(_tmp_file("legacy_s11.json"))
	var s := _track(GameSession.new(gd, _make_llm(gd), TestFixtures.tree(), null, store))
	s.ratings_background = false
	var lres: Dictionary = s.load_dict(dump)
	assert_bool(bool(lres.get("ok", false))).is_true()
	assert_int(s.continue_generation).is_equal(1)
	assert_int(s.fated_continue_generation).is_equal(1)
	assert_that(s.heir_baselines).is_equal({})
	assert_bool(s.player.ever_joined_sect).is_equal(s.player.sect_id != "")

	# Record durable breakthrough age + milestone, log a breakthrough event, then S11-prune ALL WorldDB events.
	s.player.realm_index = 1
	s.player.age = 44.5
	s.player.breakthrough_ages[1] = 44.5
	s.db.log_event(s.year, s.season, "player_breakthrough", "Trúc Cơ", [s.player.id], [s.player.location_id], [], {"refs": {"realm": str(s.gd.realm(1).name)}})
	s.player.age = 88.0   # simulate later aging / Cap #23 burn
	s._record_milestone("cross_realm_win")
	s.sync_player()
	var ev_ids: Array = s.db.all("events").map(func(e): return str(e.id))
	var pruned_n: int = s.db.prune_events(ev_ids)
	assert_int(pruned_n).is_greater(0)
	assert_int(s.db.events_of(s.player.id).size()).is_equal(0)

	assert_float(s.achievements.age_bt(s, s.player, 1)).is_equal_approx(44.5, 0.001)
	var out: Dictionary = s.run(func() -> Dictionary: return {"ok": true, "lines": []})
	var earned_ids: Array = _ids(Array(out.get("newly_earned_achievements", [])))
	assert_bool(earned_ids.has("thieu_nien_truc_co")).is_true()
	assert_bool(earned_ids.has("vuot_cap_chien_thang")).is_true()


func _make_disciple_heir(s: GameSession, realm_idx: int) -> String:
	var h := TestFixtures.character({"hoa": 70.0, "moc": 65.0}, 55, realm_idx, 0)
	h.name = "Đệ Tử Kế Thừa"
	h.is_player = false
	h.alive = true
	h.age = 24.0
	h.location_id = s.player.location_id
	h.home_id = s.player.home_id
	h.master_id = s.player.id
	var hid: String = s.db.add("people", h.to_dict())
	Ties.set_master(s.gd, s.db, hid, s.player.id, s.season_index())
	return hid
