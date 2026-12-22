extends DaoTestSuite
## Unit tests for Slice 2C Lane 3 — #36 Debug Terminal P0 hardening
## (design/gdd/debug-terminal.md: AC-DBG-T01, T02, T03a, T03b, T04, T06, AC-DBG-20a/b, AC-DBG-22).

const _TerminalMain := preload("res://src/debug_terminal/terminal_main.gd")

var _tmp_dirs: Array[String] = []
var _sessions: Array[GameSession] = []
var _seq: int = 0


func after_test() -> void:
	for s in _sessions:
		if s != null:
			s.shutdown()
	_sessions.clear()
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()
	super.after_test()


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
	var data: GameData = gd if gd != null else TestFixtures.small_game_data(false)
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
	var use_seed: int = 4242 if app.gd == TestFixtures.small_game_data(false) else seed_v
	var s := TestFixtures.cached_session(
		use_seed,
		{"mode": "roll", "name": "Tester", "gender": "male", "origin": "tan_tu", "playthrough_mode": KarmicRules.MODE_ONE_LIFE},
		app.gd,
		app.llm,
		app.codex_store
	)
	s.playthrough_mode = mode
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


func test_load_failure_retains_prior_session_identity_and_state() -> void:
	var app := _make_app()
	var orig := _start_session(app, 205)

	# Mutate live session state so digest reflects non-default state, then craft an invalid saved dict.
	orig.player.linh_thach += 1234
	orig.sync_player()
	var bad_state_dict: Dictionary = orig.to_dict(true)
	bad_state_dict["playthrough_mode"] = "corrupt_mode_xyz"
	assert_eq(app.store.write("bad_state_slot", bad_state_dict), OK, "wrote invalid-state save fixture")
	assert_eq(app.store.write("bad_version_slot", {"version": 999}), OK, "wrote bad-version save fixture")

	# Write unparseable raw JSON directly to disk for the corrupt-JSON case.
	var corrupt_path: String = app.store.describe_path("corrupt_json_slot")
	var cf := FileAccess.open(corrupt_path, FileAccess.WRITE)
	assert_true(cf != null, "created corrupt JSON save fixture")
	cf.store_string("{not valid json")
	cf.close()

	# Attach an uncancelled sentinel batch so we also prove failed _load() never shuts down the prior session.
	var active_batch := SeasonBatch.new(orig.ratings)
	active_batch.ran = true
	orig._rating_batch = active_batch
	var before_digest: String = TestFixtures.state_digest(orig)

	var failure_cases: Array = [
		["missing_slot", "missing_slot_xyz", "No save"],
		["corrupt_json", "corrupt_json_slot", "No save"],
		["bad_version", "bad_version_slot", "not supported"],
		["invalid_state", "bad_state_slot", "unrecognized playthrough_mode"],
	]
	for entry in failure_cases:
		var lbl: String = str(entry[0])
		var slot: String = str(entry[1])
		var expected_msg: String = str(entry[2])
		app.io.captured.clear()
		app.execute("load " + slot)
		var out: String = "\n".join(app.io.captured)
		assert_true(out.contains(expected_msg), "%s printed expected error '%s': %s" % [lbl, expected_msg, out])
		assert_true(is_same(app.session, orig), "%s retained prior app.session object identity" % lbl)
		assert_eq(TestFixtures.state_digest(app.session), before_digest, "%s preserved prior session state_digest" % lbl)
		assert_true(is_same(orig._rating_batch, active_batch), "%s did not clear prior _rating_batch" % lbl)
		assert_false(active_batch._cancelled, "%s did not cancel prior _rating_batch" % lbl)


# --- 3. Read-only purity: power_lines, rankings, _market, _pick_market (AC-DBG-T03a/b) -----------

func test_readonly_purity_views_and_market() -> void:
	# Dedicated GameData with Power Rankings ENABLED (so power_lines & rankings run their full read paths!).
	var gd_rank := TestFixtures.small_game_data(true, 1, 1)

	var app := _make_app(gd_rank)
	var s := GameSession.new(gd_rank, app.llm, TestFixtures.tree(), app.codex_store)
	s.ratings_background = false
	s.new_game_with_world(
		4242,
		{"mode": "roll", "name": "Tester", "gender": "male", "origin": "tan_tu", "playthrough_mode": KarmicRules.MODE_ONE_LIFE},
		TestFixtures.cached_small_world(4242)
	)
	app.session = s
	_sessions.append(s)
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

	var before_json: String = TestFixtures.state_digest(s)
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
	assert_eq(TestFixtures.state_digest(s), before_json, "session.to_dict() byte-identical before and after read-only calls")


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


# --- 7. Story 007: --codex-file=, _is_float_arg, pending_perk_offer & pending_way_glimpse --------

func test_codex_file_equals_and_test_mode_isolation() -> void:
	var r_eq: Dictionary = _TerminalMain.resolve_codex_path(PackedStringArray(["--demo", "--codex-file=/tmp/c.json"]))
	assert_true(bool(r_eq.get("ok", false)), "--codex-file= accepted")
	assert_eq(str(r_eq.get("path", "")), "/tmp/c.json", "--codex-file= overrides --demo isolation")

	var r_sp: Dictionary = _TerminalMain.resolve_codex_path(PackedStringArray(["--codex-file", "/tmp/c2.json"]))
	assert_true(bool(r_sp.get("ok", false)) and str(r_sp.get("path", "")) == "/tmp/c2.json")

	var r_empty: Dictionary = _TerminalMain.resolve_codex_path(PackedStringArray(["--codex-file="]))
	assert_false(bool(r_empty.get("ok", true)), "empty --codex-file= fails cleanly")
	assert_eq(_TerminalMain.run(PackedStringArray(["--codex-file="])), 1, "--codex-file= exits 1")

	for flag in ["--demo", "--shot-and-quit", "--windowed-run", "--commands"]:
		var r_iso: Dictionary = _TerminalMain.resolve_codex_path(PackedStringArray([flag]))
		assert_true(bool(r_iso.get("ok", false)) and str(r_iso.get("path", "")) == "", "%s isolates codex to memory" % flag)

	var r_def: Dictionary = _TerminalMain.resolve_codex_path(PackedStringArray([]))
	assert_true(bool(r_def.get("ok", false)) and str(r_def.get("path", "")) == "user://codex.json")


func test_is_float_arg_and_pending_perk_way_modal_precedence() -> void:
	assert_true(TerminalApp._is_float_arg("80"))
	assert_true(TerminalApp._is_float_arg("80.5"))
	assert_false(TerminalApp._is_float_arg("abc"))
	assert_false(TerminalApp._is_float_arg(""))
	assert_false(TerminalApp._is_float_arg("inf"))

	var app := _make_app()
	var s := _start_session(app, 707)
	var perk_id: String = str(ProgressionEdges.perks(app.gd)[0].get("id", ""))
	var way_ids: PackedStringArray = DaoWay.way_ids(app.gd)
	var way_id: String = str(way_ids[0]) if not way_ids.is_empty() else ""
	assert_true(perk_id != "" and way_id != "")

	s.pending_perk_offer = [perk_id]
	s.pending_way_glimpse = {"realm": 1, "offer": [way_id], "slot_key": "1", "source_event": "test"}
	s.pending_event = _make_dummy_event()

	# pending_perk_offer beats pending_way_glimpse and pending_event.
	app.io.captured.clear()
	app.execute("cul 1")
	assert_true("\n".join(app.io.captured).contains("Destiny Perk"), "cul blocked by pending_perk_offer")
	app.io.captured.clear()
	app.execute("way_pick decline")
	assert_true("\n".join(app.io.captured).contains("Destiny Perk"), "way_pick blocked while pending_perk_offer active")
	app.io.captured.clear()
	app.execute("1")
	assert_true("\n".join(app.io.captured).contains("» commit_perk " + perk_id), "bare 1 resolves perk offer first")
	assert_true(s.pending_perk_offer.is_empty(), "perk offer resolved")

	# Next: pending_way_glimpse beats pending_event.
	app.io.captured.clear()
	app.execute("choose 1")
	assert_true("\n".join(app.io.captured).contains("Way Glimpse"), "choose blocked while pending_way_glimpse active")
	app.io.captured.clear()
	app.execute("way_pick decline")
	assert_false(s.has_pending_way_glimpse(), "way_pick decline clears pending_way_glimpse")
	assert_true(s.has_pending_event(), "pending_event remains waiting after way glimpse cleared")


# --- 8. Story 014 AC-4: --data-dir error exit (AC-DC-13) & _save() stale meta sidecar removal (AC-SL-17) ---

func test_data_dir_errors_return_exit_code_1_and_missing_dir_arg_exits_1() -> void:
	# Missing --data-dir value exits 1 cleanly.
	assert_eq(_TerminalMain.run(PackedStringArray(["--data-dir"])), 1, "trailing --data-dir without path exits 1")

	# Empty directory triggers DataRegistry.errors -> TerminalMain.run exits 1 (AC-DC-13).
	var empty_dir: String = _make_tmp_dir("empty_data_dir")
	assert_eq(_TerminalMain.run(PackedStringArray(["--data-dir", empty_dir, "--no-llm", "--exit-after-commands"])), 1,
		"empty --data-dir exits 1 on DataRegistry.errors")

	# Directory with corrupt JSON triggers DataRegistry.errors -> TerminalMain.run exits 1 (AC-DC-13).
	var bad_json_dir: String = _make_tmp_dir("bad_json_data_dir")
	var bad_file := FileAccess.open(ProjectSettings.globalize_path(bad_json_dir).path_join("broken.json"), FileAccess.WRITE)
	assert_true(bad_file != null, "created corrupt JSON fixture")
	bad_file.store_string("{not valid json")
	bad_file.close()
	assert_eq(_TerminalMain.run(PackedStringArray(["--data-dir", bad_json_dir, "--no-llm", "--exit-after-commands"])), 1,
		"corrupt JSON in --data-dir exits 1 on DataRegistry.errors")


func test_terminal_save_deletes_preexisting_meta_sidecar() -> void:
	var app := _make_app()
	var _s := _start_session(app, 808)
	var meta_store := SaveStore.new(app.store.root.path_join("meta"))

	# Seed pre-existing UI metadata sidecars for a CLI slot, a diacritic/spaced slot, autosave, and an unrelated slot.
	var cli_slot: String = "terminal_sidecar_01"
	var norm_cli: String = SaveStore.normalize_slot(cli_slot)
	var spaced_slot: String = "Lưu Thử 02"
	var norm_spaced: String = SaveStore.normalize_slot(spaced_slot)
	assert_eq(meta_store.write(norm_cli, {"player_name": "Stale CLI", "year": 777}), OK)
	assert_eq(meta_store.write(norm_spaced, {"player_name": "Stale Hero", "year": 999}), OK)
	assert_eq(meta_store.write("autosave", {"player_name": "Stale Auto", "year": 888}), OK)
	assert_eq(meta_store.write("unrelated_slot", {"player_name": "Keep Me", "year": 1}), OK)
	assert_true(FileAccess.file_exists(meta_store.describe_path(norm_cli)), "precondition: CLI meta sidecar exists")
	assert_true(FileAccess.file_exists(meta_store.describe_path(norm_spaced)), "precondition: normalized meta sidecar exists")
	assert_true(FileAccess.file_exists(meta_store.describe_path("autosave")), "precondition: autosave meta sidecar exists")

	# Saving via execute("save <slot>") deletes <root>/meta/<slot>.json while keeping unrelated sidecars intact (AC-SL-17).
	app.io.captured.clear()
	app.execute("save " + cli_slot)
	assert_true(app.store.read(cli_slot) is Dictionary, "CLI save file written")
	assert_false(FileAccess.file_exists(meta_store.describe_path(norm_cli)), "CLI <root>/meta/<slot>.json sidecar deleted by _save()")
	assert_true(meta_store.read(norm_cli) == null, "CLI meta sidecar no longer readable")
	assert_true(meta_store.read("unrelated_slot") is Dictionary, "unrelated meta sidecar preserved")

	# Saving with spaces/diacritics directly through _save() deletes normalized <root>/meta/<slot>.json (AC-SL-17).
	app._save([spaced_slot])
	assert_true(app.store.read(spaced_slot) is Dictionary, "normalized save file written")
	assert_false(FileAccess.file_exists(meta_store.describe_path(norm_spaced)), "normalized <root>/meta/<slot>.json sidecar deleted by _save()")
	assert_true(meta_store.read(norm_spaced) == null, "normalized meta sidecar no longer readable")
	assert_true(meta_store.read("unrelated_slot") is Dictionary, "unrelated meta sidecar preserved after spaced save")

	# Saving with default slot ("save") deletes <root>/meta/autosave.json (AC-SL-17).
	app._save([])
	assert_true(app.store.read("autosave") is Dictionary, "autosave file written")
	assert_false(FileAccess.file_exists(meta_store.describe_path("autosave")), "autosave <root>/meta/autosave.json sidecar deleted by _save()")
	assert_true(meta_store.read("autosave") == null, "autosave meta sidecar no longer readable")
	assert_true(meta_store.read("unrelated_slot") is Dictionary, "unrelated meta sidecar still preserved")
