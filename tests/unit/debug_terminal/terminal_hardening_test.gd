extends DaoTestSuite
## Unit tests for Slice 2C Lane 3 — #36 Debug Terminal P0 hardening
## (design/gdd/debug-terminal.md: AC-DBG-T01, T02, T03a, T03b, T04, T06, AC-DBG-20a/b, AC-DBG-22).

const _TerminalMain := preload("res://src/debug_terminal/terminal_main.gd")

var _tmp_dirs: Array[String] = []
var _sessions: Array[GameSession] = []
var _seq: int = 0
static var _cached_save_one_life: Dictionary = {}
static var _cached_save_continue: Dictionary = {}


func after_test() -> void:
	for s in _sessions:
		if s != null:
			s.shutdown()
	_sessions.clear()
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_term_hardening_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
	var abs_p: String = ProjectSettings.globalize_path(rel)
	DirAccess.make_dir_recursive_absolute(abs_p)
	_tmp_dirs.append(abs_p)
	return rel


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for name in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(name))
	DirAccess.remove_absolute(dir_path)


func _make_app(gd: GameData = null) -> TerminalApp:
	var data: GameData = gd if gd != null else TestFixtures.game_data()
	var io := TerminalIO.new()
	io.capture = true
	io.scripted_only = true
	io.color = false
	var llm := LlmService.new(data)
	llm.enabled = false
	var app := TerminalApp.new(data, llm, io)
	app.store = SaveStore.new(_make_tmp_dir("saves"))
	app.achievements = Achievements.new(data, AchievementStore.new(""))
	app.codex_store = CodexStore.new("")
	return app


func _start_session(app: TerminalApp, seed_v: int = 77, mode: String = "one_life") -> GameSession:
	var s := GameSession.new(app.gd, app.llm, null, app.codex_store)
	s.ratings_background = false
	var use_default_gd: bool = app.gd == TestFixtures.game_data()
	if use_default_gd and mode == KarmicRules.MODE_ONE_LIFE and not _cached_save_one_life.is_empty():
		var lr: Dictionary = s.load_dict(_cached_save_one_life.duplicate(true))
		assert_true(bool(lr.get("ok", false)), "cached one_life session loads cleanly")
	elif use_default_gd and mode == KarmicRules.MODE_CONTINUE and not _cached_save_continue.is_empty():
		var lr2: Dictionary = s.load_dict(_cached_save_continue.duplicate(true))
		assert_true(bool(lr2.get("ok", false)), "cached continue session loads cleanly")
	else:
		s.new_game(seed_v, {"mode": "roll", "name": "Tester", "gender": "male", "origin": "tan_tu", "playthrough_mode": mode})
		if use_default_gd and mode == KarmicRules.MODE_ONE_LIFE:
			_cached_save_one_life = s.to_dict().duplicate(true)
		elif use_default_gd and mode == KarmicRules.MODE_CONTINUE:
			_cached_save_continue = s.to_dict().duplicate(true)
	app.session = s
	_sessions.append(s)
	return s


func _make_dummy_event() -> Dictionary:
	return {
		"title": "Test Encounter",
		"text": "A test encounter blocks the road.",
		"place_id": "l1",
		"source": "test:modal",
		"choices": [
			{
				"label": "Walk away",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "You walk away.", "effects": []},
				"failure": {"text": "You stumble.", "effects": []},
			},
		],
	}


func _find_living_npc_id(s: GameSession) -> String:
	for p in s.db.all("people"):
		if bool(p.get("alive", false)) and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			return str(p.id)
	return ""


# --- 1. Modal-state precedence & mercy command (AC-DBG-T01) --------------------------------------

func test_modal_precedence_life_over_succession_beats_event_and_mercy() -> void:
	var app := _make_app()
	var s := _start_session(app, 101, KarmicRules.MODE_CONTINUE)
	var npc_id: String = _find_living_npc_id(s)
	assert_true(npc_id != "", "world has at least one living NPC")

	# Put session into STATUS_SUCCESSION with BOTH pending_event and pending_mercy set simultaneously.
	s.player.alive = false
	s.life_over = true
	s.playthrough_status = KarmicRules.STATUS_SUCCESSION
	s.pending_event = _make_dummy_event()
	s.pending_mercy = {"target_id": npc_id, "title": "Duel"}

	var year_before: int = s.year
	var season_before: int = s.season

	app.io.captured.clear()
	app.execute("cul 1")
	assert_true("\n".join(app.io.captured).contains("succession awaits"), "life_over/succession blocks cul")

	app.io.captured.clear()
	app.execute("choose 1")
	assert_true("\n".join(app.io.captured).contains("succession awaits"), "life_over/succession blocks choose even when pending_event is set")

	app.io.captured.clear()
	app.execute("mercy spare")
	assert_true("\n".join(app.io.captured).contains("succession awaits"), "life_over/succession blocks mercy even when pending_mercy is set")
	assert_true(s.has_pending_mercy(), "mercy not consumed while life_over")

	# Bare '1' MUST route to 'succession' (never 'choose 1' and never 'new'!)
	app.io.captured.clear()
	app.execute("1")
	var out_1: String = "\n".join(app.io.captured)
	assert_true(out_1.contains("» succession"), "bare 1 routes to succession under STATUS_SUCCESSION")
	assert_false(out_1.contains("» choose 1"), "bare 1 does not route to choose when life_over")
	assert_false(out_1.contains("» new"), "bare 1 never steers directly to new during STATUS_SUCCESSION")
	assert_true(out_1.contains("SUCCESSION (LUÂN HỒI KẾ THỪA)"), "succession view printed")
	assert_eq(s.year, year_before)
	assert_eq(s.season, season_before)


func test_modal_precedence_pending_event_beats_pending_mercy_and_allows_free_reads() -> void:
	var app := _make_app()
	var s := _start_session(app, 102)
	var npc_id: String = _find_living_npc_id(s)
	s.pending_event = _make_dummy_event()
	s.pending_mercy = {"target_id": npc_id, "title": "Duel"}

	# Time-passing commands & subcommands MUST be blocked by pending_event before pickers open.
	for cmd in ["cul 1", "work build dummy", "works build dummy", "array some_city", "formation build", "abode raise", "mercy spare"]:
		app.io.captured.clear()
		app.execute(cmd)
		assert_true("\n".join(app.io.captured).contains("An event is waiting"), "'%s' blocked by pending_event" % cmd)

	# Read-only and zero-season free forms MUST NOT be over-blocked by pending_event (AC-DBG-20a).
	for free_cmd in ["work", "works", "abode", "abode sleep nonexistent", "teleport", "array", "formation"]:
		app.io.captured.clear()
		app.execute(free_cmd)
		assert_false("\n".join(app.io.captured).contains("An event is waiting"), "'%s' is not over-blocked by pending_event" % free_cmd)

	# Bare '1' routes to 'choose 1' (event takes precedence over mercy).
	app.io.captured.clear()
	app.execute("1")
	var out_choose: String = "\n".join(app.io.captured)
	assert_true(out_choose.contains("» choose 1"), "bare 1 routes to choose 1 while pending_event active")
	assert_false(s.has_pending_event(), "pending_event resolved")
	assert_true(s.has_pending_mercy(), "pending_mercy still waiting after event cleared")


func test_mercy_command_and_pending_mercy_guard_and_nonblocking_tribulation_reward() -> void:
	var app := _make_app()
	var s := _start_session(app, 103)
	var npc_id: String = _find_living_npc_id(s)
	s.pending_mercy = {"target_id": npc_id, "title": "Roadside Duel"}

	# Time-passing commands blocked while mercy is pending; read-only forms stay allowed.
	for blocked in ["cul 1", "work build dummy", "works build dummy", "array some_city", "formation build", "abode claim"]:
		app.io.captured.clear()
		app.execute(blocked)
		assert_true("\n".join(app.io.captured).contains("A mercy decision is waiting"), "'%s' blocked by pending_mercy" % blocked)

	for allowed in ["work", "works", "abode", "teleport", "array", "status"]:
		app.io.captured.clear()
		app.execute(allowed)
		assert_false("\n".join(app.io.captured).contains("A mercy decision is waiting"), "'%s' allowed while pending_mercy" % allowed)

	# Invalid mercy arg prints usage and preserves pending_mercy.
	app.io.captured.clear()
	app.execute("mercy bogus")
	assert_true("\n".join(app.io.captured).contains("Usage: mercy [spare|kill]"), "invalid mercy arg prints usage")
	assert_true(s.has_pending_mercy(), "pending_mercy preserved on usage error")

	# Bare '1' routes to 'mercy', prompts picker, and picking 1 spares the foe.
	app.io.scripted = ["1"]
	app.io.captured.clear()
	app.execute("1")
	var out_spare: String = "\n".join(app.io.captured)
	assert_true(out_spare.contains("» mercy"), "bare 1 routes to mercy when pending_mercy is top modal")
	assert_false(out_spare.contains("Unknown command"), "mercy command recognized")
	assert_false(s.has_pending_mercy(), "pending_mercy cleared after spare")
	assert_true(bool(s.db.get_record("people", npc_id).get("alive", false)), "spared NPC stays alive")

	# Direct 'mercy kill' kills the foe cleanly.
	s.pending_mercy = {"target_id": npc_id, "title": "Rematch"}
	app.io.captured.clear()
	app.execute("mercy kill")
	assert_false(s.has_pending_mercy(), "pending_mercy cleared after kill")
	assert_false(bool(s.db.get_record("people", npc_id).get("alive", true)), "killed NPC marked dead")

	# pending_tribulation_reward is non-time-blocking and surfaced in _turn_actions().
	s.pending_tribulation_reward = {
		"step_id": "test_step",
		"choices": [{"label": "Spirit Stone Cache", "kind": "item", "qty": 1, "rarity": 2}],
	}
	var actions: Array = app._turn_actions(s)
	assert_true(actions.any(func(a): return str(a.get("command", "")).begins_with("tribulation reward")),
		"pending_tribulation_reward surfaced in turn actions")
	var season_before: int = s.season_index()
	app.io.captured.clear()
	app.execute("cul 1")
	assert_true(s.season_index() > season_before, "pending_tribulation_reward does not block time-passing cul")


# --- 2. session.shutdown() on new, load, quit, and EOF (AC-DBG-T02) ------------------------------

func test_session_shutdown_on_new_load_quit_and_eof() -> void:
	var app := _make_app()
	var s1 := _start_session(app, 201)

	# Save slot first, then replace via 'new quick': outgoing session must be shut down.
	app.execute("save slot_shutdown")
	var b1 := SeasonBatch.new(s1.ratings)
	var p1 := SeasonBatch.new(s1.ratings)
	s1._rating_batch = b1
	s1._rating_prev = p1
	app.execute("new quick NextLife 202")
	_sessions.append(app.session)
	assert_true(app.session != s1, "new quick created a fresh session")
	assert_true(s1._rating_batch == null and s1._rating_prev == null, "new quick shut down outgoing session batches")
	assert_true(b1._cancelled and p1._cancelled, "new quick cancelled outgoing batches")

	# Replace via 'load': outgoing session must be shut down.
	var s2: GameSession = app.session
	var b2 := SeasonBatch.new(s2.ratings)
	var p2 := SeasonBatch.new(s2.ratings)
	s2._rating_batch = b2
	s2._rating_prev = p2
	app.execute("load slot_shutdown")
	_sessions.append(app.session)
	assert_true(app.session != s2, "load swapped to loaded session")
	assert_true(s2._rating_batch == null and s2._rating_prev == null, "load shut down outgoing session batches")
	assert_true(b2._cancelled and p2._cancelled, "load cancelled outgoing batches")

	# 'quit' shuts down current session.
	var s3: GameSession = app.session
	var b3 := SeasonBatch.new(s3.ratings)
	var p3 := SeasonBatch.new(s3.ratings)
	s3._rating_batch = b3
	s3._rating_prev = p3
	app.execute("quit")
	assert_true(app.quit_requested, "quit sets quit_requested")
	assert_true(s3._rating_batch == null and s3._rating_prev == null, "quit shut down active session batches")
	assert_true(b3._cancelled and p3._cancelled, "quit cancelled active batches")

	# run() exiting on EOF shuts down active session.
	app.quit_requested = false
	var b4 := SeasonBatch.new(s3.ratings)
	var p4 := SeasonBatch.new(s3.ratings)
	s3._rating_batch = b4
	s3._rating_prev = p4
	app.io.scripted = []
	app.io.scripted_only = true
	app.run()
	assert_true(s3._rating_batch == null and s3._rating_prev == null, "EOF exit from run() shut down active session batches")
	assert_true(b4._cancelled and p4._cancelled, "EOF exit cancelled active batches")


# --- 3. Read-only purity: power_lines, rankings, _market, _pick_market (AC-DBG-T03a/b) -----------

func test_readonly_purity_views_and_market() -> void:
	# Dedicated GameData with Power Rankings ENABLED (so power_lines & rankings run their full read paths!).
	var gd_rank := GameData.load_from("res://assets/data")
	var cast: int = 0
	for n in Dictionary(gd_rank.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	gd_rank.world_gen().people.world_cultivators = cast + 20
	gd_rank.world_gen().people.world_cultivators_min = 0
	gd_rank.file("combat_rankings")["enabled"] = true
	gd_rank.file("combat_rankings")["worldgen_fight_budget"] = 0
	gd_rank.file("combat_rankings")["season_fight_budget"] = 0
	gd_rank.setup(gd_rank.registry)
	gd_rank.freeze()

	var app := _make_app(gd_rank)
	var s := _start_session(app, 303)
	assert_true(s.ratings_on(), "Power Rankings must be enabled for purity test")

	# Ensure player is at a market place whose stock_year is unset (so ensure_stock WOULD mutate if called!).
	var market_place_id: String = ""
	for p in s.db.all("places"):
		if bool(p.get("market", false)):
			market_place_id = str(p.id)
			p.erase("stock_year")
			break
	assert_true(market_place_id != "", "world has at least one market place")
	s.player.location_id = market_place_id
	s.sync_player()

	# Remove player's rating record (and one NPC's) so mutating ensure()/ranking() WOULD insert into WorldDB!
	s.db.remove(RatingService.TABLE, s.player.id)
	var npc_id: String = _find_living_npc_id(s)
	if npc_id != "":
		s.db.remove(RatingService.TABLE, npc_id)
	assert_true(s.db.get_record(RatingService.TABLE, s.player.id).is_empty(), "player starts without rating record")

	var before_json: String = JSON.stringify(s.to_dict())
	var before_rng_state: int = s.rng.state
	var before_ratings_count: int = s.db.count(RatingService.TABLE)

	var pl: Array = TerminalViews.power_lines(s)
	assert_true(pl.size() > 0 and str(pl[0]).contains("Power Rankings"), "power_lines rendered live Power Rankings breakdown")
	var rk_cur: Array = TerminalViews.rankings(s, "")
	assert_true(rk_cur.size() > 0 and str(rk_cur[0]).contains("listed"), "rankings('') rendered live ranking list")
	var rk_top: Array = TerminalViews.rankings(s, "top")
	assert_true(rk_top.size() > 0 and str(rk_top[0]).contains("Vấn Đỉnh Bảng"), "rankings('top') rendered Vấn Đỉnh Bảng")
	var exp_p: Array = TerminalViews.explain(s, "power", app.io)
	assert_true(exp_p.size() > 0 and "\n".join(exp_p).contains("Power Rankings"), "explain('power') rendered Power Rankings")

	app.io.captured.clear()
	app.execute("market")
	assert_true("\n".join(app.io.captured).contains("Market of"), "market printed listing")

	app.io.scripted = [""]
	app.io.captured.clear()
	app.execute("buy")

	assert_true(s.db.get_record(RatingService.TABLE, s.player.id).is_empty(), "power_lines/rankings never inserted player rating record")
	assert_eq(s.db.count(RatingService.TABLE), before_ratings_count, "WorldDB ratings table count unchanged")
	assert_eq(s.rng.state, before_rng_state, "session.rng.state unchanged by views & market read/picker")
	assert_eq(JSON.stringify(s.to_dict()), before_json, "session.to_dict() byte-identical before and after read-only calls")


# --- 4. work vs mission unshadowed & Option A db oracle (AC-DBG-20a, AC-DBG-22) ------------------

func test_work_vs_mission_dispatch_and_db_oracle_policy() -> void:
	# TIME_COMMANDS must not duplicate 'work' (or over-block bare work/teleport/abode).
	var work_hits: int = 0
	for c in TerminalApp.TIME_COMMANDS:
		if str(c) == "work":
			work_hits += 1
	assert_eq(work_hits, 0, "TIME_COMMANDS delegates work build to _is_time_command without duplicates")

	var app := _make_app()
	# Pre-session achievements works (achievements.md Rule 10 / AC-DBG-T06).
	app.io.captured.clear()
	app.execute("achievements")
	assert_true("\n".join(app.io.captured).contains("Thành tựu"), "pre-session achievements command works")

	# HELP labels db as dev/QA inspection oracle and 'help load' finds shared-line commands.
	app.io.captured.clear()
	app.execute("help db")
	assert_true("\n".join(app.io.captured).contains("dev/QA inspection oracle"), "HELP labels db as dev/QA oracle")
	app.io.captured.clear()
	app.execute("help load")
	assert_true("\n".join(app.io.captured).contains("load [slot]"), "help matches shared-line commands")

	var s := _start_session(app, 404)
	# 'work' and 'works' must dispatch to s.work_lines() (NOT s.mission()!).
	var expected_work: String = "\n".join(PackedStringArray(s.work_lines()))
	var season_before: int = s.season_index()
	app.io.captured.clear()
	app.execute("work")
	assert_eq(s.season_index(), season_before, "bare 'work' does not advance time like mission")
	assert_true("\n".join(app.io.captured).contains(expected_work.split("\n")[0]), "bare 'work' dispatches to work_lines()")

	app.io.captured.clear()
	app.execute("works")
	assert_eq(s.season_index(), season_before, "bare 'works' does not advance time")
	assert_true("\n".join(app.io.captured).contains(expected_work.split("\n")[0]), "bare 'works' dispatches to work_lines()")

	# db commands remain unredacted, cheat-free oracle (OQ-6 Option A / AC-DBG-22).
	app.execute("db stats")
	app.execute("db events")
	app.execute("db items")
	app.execute("db show " + s.player.id)
	assert_false(s.cheated, "db oracle commands never set session.cheated")


# --- 5. Strict numeric-arg validation & display boundary safety (AC-DBG-20b, AC-DBG-T04/T06) -----

func test_strict_numeric_arg_validation_and_zero_slice_safety() -> void:
	var app := _make_app()
	var s := _start_session(app, 505)
	var before_season: int = s.season_index()
	var before_lt: int = s.player.linh_thach
	var before_tv: float = s.player.tu_vi

	var bad_cmds: Array[String] = [
		"cul abc", "cul 0", "cul -2",
		"bequan xyz", "bequan 0",
		"abode foo bar", "abode 1 2 baz",
		"residence rent abc", "residence bogus 1", "residence buy 0",
		"harvest nope", "harvest -1",
		"refine sword abc",
		"fightlog abc", "fightlog 0",
		"choose", "choose abc", "choose 0",
		"news abc", "news -5",
		"legends abc", "legends -1",
		"tree node abc", "tree alloc abc", "tree go abc",
		"debug", "debug templates", "debug tuvi abc", "debug lt abc",
		"debug herb ngung_khi_thao abc", "debug material huyen_hoang_thach abc",
		"debug tp abc", "debug item artifact abc",
		"buildgen nonexistent_arch", "buildgen kiem_tu abc", "buildgen kiem_tu 99",
		"continent abc", "continent place abc",
		"rankings 99", "rankings no_such_realm",
		"slot main abc", "slot auxX 1",
		"heir p1 abc", "rebirth bogus_opt",
	]
	for cmd in bad_cmds:
		app.io.captured.clear()
		app.execute(cmd)
		assert_true(app.io.captured.size() > 0, "'%s' emitted feedback" % cmd)

	assert_eq(s.season_index(), before_season, "no malformed command advanced time")
	assert_eq(s.player.linh_thach, before_lt, "no malformed command mutated linh_thach")
	assert_eq(s.player.tu_vi, before_tv, "no malformed command mutated tu_vi")
	assert_false(s.cheated, "invalid debug/buildgen or debug templates never taint session.cheated")

	# news 0 and legends 0 print 0 lines (no .slice(-0) full-DB dump).
	app.io.captured.clear()
	app.execute("news 0")
	assert_eq(app.io.captured.size(), 0, "news 0 prints zero items")
	app.io.captured.clear()
	app.execute("legends 0")
	assert_eq(app.io.captured.size(), 0, "legends 0 prints zero items")

	# bar() with width <= 0 returns "" without negative repeat() error.
	assert_eq(TerminalViews.bar(app.io, 0.5, 0, "32"), "", "bar width 0 returns empty")
	assert_eq(TerminalViews.bar(app.io, 0.5, -4, "32"), "", "bar negative width returns empty")

	# tribulation_preview() formats sub-1% chances without 100x blowup and clamps negative/omitted weights.
	var prev := {
		"wave_count": 3,
		"chance": 0.005,
		"pool": [
			{"id": "b1", "name": "BossOne", "weight": -2.0},
			{"id": "b2", "name": "BossTwo"},
			{"id": "b3", "name": "BossThree", "weight": 2.0},
		],
	}
	var plines: String = "\n".join(TerminalViews.tribulation_preview(prev, app.io))
	assert_true(plines.contains("0.5%"), "0.005 formats as 0.5%, never 50.0%")
	assert_true(plines.contains("BossOne [] weight 0.0 (0%)"), "negative weight clamped to 0.0")
	assert_true(plines.contains("BossTwo [] weight 0.0 (0%)"), "missing weight defaults consistently to 0.0")
	assert_true(plines.contains("BossThree [] weight 2.0 (100%)"), "valid weight gets 100% share")


# --- 6. CLI --set cheated flag & fail-fast flag validation (AC-DBG-T06) --------------------------

func test_force_cheated_and_cli_flag_validation() -> void:
	var app := _make_app()
	app.force_cheated = true
	app.execute("new quick Overridden 606")
	_sessions.append(app.session)
	assert_true(app.session.cheated, "CLI --set override marks new session cheated = true")

	# Saving and loading with force_cheated also preserves cheated = true.
	app.session.cheated = false
	app.execute("save ov_slot")
	app.execute("load ov_slot")
	_sessions.append(app.session)
	assert_true(app.session.cheated, "CLI --set override marks loaded session cheated = true")

	# Fail-fast CLI errors for bad --seed and trailing value-less flags.
	assert_eq(_TerminalMain.run(PackedStringArray(["--seed", "abc"])), 1, "non-integer --seed exits 1")
	assert_eq(_TerminalMain.run(PackedStringArray(["--seed"])), 1, "trailing --seed exits 1")
	assert_eq(_TerminalMain.run(PackedStringArray(["--commands"])), 1, "trailing --commands exits 1")
	assert_eq(_TerminalMain.run(PackedStringArray(["--no-llm", "--exit-after-commands"])), 0, "--exit-after-commands exits 0 cleanly without hanging")
