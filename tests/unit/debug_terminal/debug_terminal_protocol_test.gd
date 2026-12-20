extends DaoTestSuite
## Unit tests for Debug Terminal --json NDJSON protocol, --stay-open persistent mode,
## and inline --commands / repeatable --cmd parsing.

const _TerminalMain := preload("res://src/debug_terminal/terminal_main.gd")

var _sessions: Array[GameSession] = []


func after_test() -> void:
	for s in _sessions:
		if s != null:
			s.shutdown()
	_sessions.clear()
	super.after_test()


func _make_app() -> TerminalApp:
	var data: GameData = TestFixtures.small_game_data(false)
	var io := TerminalIO.new()
	io.capture = true
	io.suppress_stdout = true
	io.scripted_only = true
	io.color = true
	var llm := LlmService.new(data)
	llm.enabled = false
	var app := TerminalApp.new(data, llm, io)
	app.achievements = Achievements.new(data, AchievementStore.new(""))
	app.codex_store = CodexStore.new("")
	return app


func _attach_session(app: TerminalApp) -> GameSession:
	var s := TestFixtures.cached_session(
		77,
		{"mode": "roll", "name": "ProtoHero", "gender": "male", "origin": "tan_tu", "playthrough_mode": KarmicRules.MODE_ONE_LIFE},
		app.gd,
		app.llm,
		app.codex_store
	)
	app.session = s
	_sessions.append(s)
	return s


func test_parse_protocol_line_handles_plain_json_comments_and_errors() -> void:
	var skip_blank: Dictionary = TerminalApp.parse_protocol_line("   ")
	assert_eq(str(skip_blank.get("kind", "")), "skip", "blank line skipped")

	var skip_comment: Dictionary = TerminalApp.parse_protocol_line("# comment")
	assert_eq(str(skip_comment.get("kind", "")), "skip", "comment line skipped")

	var plain: Dictionary = TerminalApp.parse_protocol_line("  status  ")
	assert_eq(str(plain.get("kind", "")), "cmd", "plain command parsed")
	assert_eq(str(plain.get("cmd", "")), "status", "plain command trimmed")
	assert_false(bool(plain.get("has_id", true)), "plain command has no id")

	var json_int_id: Dictionary = TerminalApp.parse_protocol_line('{"id": 42, "cmd": "cul 1"}')
	assert_eq(str(json_int_id.get("kind", "")), "cmd", "json command parsed")
	assert_eq(str(json_int_id.get("cmd", "")), "cul 1", "json cmd extracted")
	assert_true(bool(json_int_id.get("has_id", false)), "json id detected")
	assert_eq(typeof(json_int_id.get("id")), TYPE_INT, "integer JSON id preserved as int")
	assert_eq(int(json_int_id.get("id", 0)), 42, "json id value matches")

	var json_str_id: Dictionary = TerminalApp.parse_protocol_line('{"id": "req-7", "command": "look"}')
	assert_eq(str(json_str_id.get("cmd", "")), "look", "alias 'command' key accepted")
	assert_eq(str(json_str_id.get("id", "")), "req-7", "string id preserved")

	var bad_json: Dictionary = TerminalApp.parse_protocol_line("{not json")
	assert_eq(str(bad_json.get("kind", "")), "error", "malformed JSON returns error")

	var missing_cmd: Dictionary = TerminalApp.parse_protocol_line('{"id": 9}')
	assert_eq(str(missing_cmd.get("kind", "")), "error", "missing cmd returns error")
	assert_true(bool(missing_cmd.get("has_id", false)), "missing cmd preserves id")


func test_execute_json_suppresses_ansi_and_populates_structured_data() -> void:
	var app := _make_app()
	var s := _attach_session(app)
	var before_digest: String = TestFixtures.state_digest(s)
	var before_rng: int = s.rng.state

	var st: Dictionary = app.execute_json("status", true, 1)
	assert_eq(str(st.get("type", "")), "result", "type is result")
	assert_eq(int(st.get("id", 0)), 1, "id echoed")
	assert_eq(str(st.get("command", "")), "status", "command echoed")
	assert_true(bool(st.get("ok", false)), "status ok")
	assert_eq(str(st.get("error", "x")), "", "status error empty")
	assert_false(str(st.get("output", "")).contains("\u001b"), "no ANSI escape codes in output")
	assert_false(str(st.get("output", "")).contains("━━━"), "no ASCII border rules in JSON output")
	assert_true(st.get("data") is Dictionary, "status populates structured data")
	var st_data: Dictionary = st.get("data") as Dictionary
	assert_eq(str((st_data.get("player") as Dictionary).get("name", "")), "ProtoHero", "player name in status data")

	for inspect_cmd in ["sheet", "look", "map", "sect", "inv", "field", "recipes", "goals", "db stats", "help"]:
		var res: Dictionary = app.execute_json(inspect_cmd)
		assert_true(bool(res.get("ok", false)), "'%s' ok in JSON mode" % inspect_cmd)
		assert_true(res.get("data") is Dictionary, "'%s' populates structured data" % inspect_cmd)
		assert_false(str(res.get("output", "")).contains("\u001b"), "'%s' has no ANSI codes" % inspect_cmd)

	# Read-only purity: none of the JSON inspection commands mutated state or RNG.
	assert_eq(s.rng.state, before_rng, "JSON inspections did not mutate session.rng")
	assert_eq(TestFixtures.state_digest(s), before_digest, "JSON inspections did not mutate WorldDB/session state")


func test_execute_json_errors_and_state_change_diffs() -> void:
	var app := _make_app()
	var _s := _attach_session(app)

	var bad: Dictionary = app.execute_json("totally_unknown_cmd", true, 99)
	assert_false(bool(bad.get("ok", true)), "unknown command sets ok=false")
	assert_eq(int(bad.get("id", 0)), 99, "error response preserves id")
	assert_true(str(bad.get("error", "")).contains("Unknown command"), "error field describes unknown command")
	assert_true(bad.get("data") == null, "error response has null data")

	var cul: Dictionary = app.execute_json("cul 1", true, 100)
	assert_true(bool(cul.get("ok", false)), "cul 1 succeeded")
	assert_true(cul.get("data") is Dictionary, "state-changing command includes structured data")
	var cul_data: Dictionary = cul.get("data") as Dictionary
	assert_true(cul_data.has("changes") and not Array(cul_data.get("changes", [])).is_empty(), "cul 1 includes non-empty StateSnapshot changes")


func test_stay_open_ndjson_loop_emits_ready_results_and_bye_over_single_session() -> void:
	var app := _make_app()
	var _s := _attach_session(app)
	app.json_mode = true
	app.stay_open = true
	app.io.scripted = [
		'{"id": 1, "cmd": "status"}',
		"",
		"# ignored comment",
		"look",
		"{malformed",
		'{"id": 4, "cmd": "quit"}',
	]
	app.io.scripted_only = true
	app.run()

	# Expect: ready + 4 results (status, look, malformed, quit) + bye = 6 NDJSON lines.
	assert_eq(app.io.captured.size(), 6, "emitted exact NDJSON sequence without empty-line noise")
	var parsed: Array[Dictionary] = []
	for raw in app.io.captured:
		var jp := JSON.new()
		assert_eq(jp.parse(raw), OK, "every stdout line is valid JSON: %s" % raw)
		assert_true(jp.data is Dictionary, "every line parses to a JSON object")
		parsed.append(jp.data as Dictionary)

	assert_eq(str(parsed[0].get("type", "")), "ready", "first line is ready")
	assert_eq(int(parsed[0].get("protocol_version", 0)), 1, "ready includes protocol_version=1")
	assert_eq(str(parsed[0].get("mode", "")), "stay_open", "ready reports stay_open mode")
	assert_eq(str(parsed[1].get("type", "")), "result", "second line is status result")
	assert_eq(int(parsed[1].get("id", 0)), 1, "status result echoes id=1")
	assert_true(bool(parsed[1].get("ok", false)), "status ok")
	assert_eq(str(parsed[2].get("command", "")), "look", "plain look command ran")
	assert_false(bool(parsed[3].get("ok", true)), "malformed JSON line returned ok=false")
	assert_eq(str(parsed[4].get("command", "")), "quit", "quit command emitted result")
	assert_eq(str(parsed[5].get("type", "")), "bye", "final line is bye")


func test_parse_command_args_and_store_isolation_for_automation_flags() -> void:
	var io := TerminalIO.new()
	var res: Dictionary = _TerminalMain.parse_command_args(
		PackedStringArray(["--commands", "status; look", "--cmd", "sect", "--cmd=db stats"]),
		io
	)
	assert_true(bool(res.get("ok", false)), "inline --commands and repeated --cmd parsed cleanly")
	assert_true(bool(res.get("had_inline", false)), "had_inline flagged true")
	assert_eq(io.scripted.size(), 4, "all 4 commands queued in CLI order")
	assert_eq(str(io.scripted[0]), "status")
	assert_eq(str(io.scripted[1]), "look")
	assert_eq(str(io.scripted[2]), "sect")
	assert_eq(str(io.scripted[3]), "db stats")

	var bad_file: Dictionary = _TerminalMain.parse_command_args(
		PackedStringArray(["--commands", "res://nonexistent_commands.txt"]),
		TerminalIO.new()
	)
	assert_false(bool(bad_file.get("ok", true)), "missing file path fails cleanly")

	var bad_cmd: Dictionary = _TerminalMain.parse_command_args(PackedStringArray(["--cmd"]), TerminalIO.new())
	assert_false(bool(bad_cmd.get("ok", true)), "trailing --cmd fails cleanly")

	# Automation flags isolate achievements and codex to in-memory ("") unless overridden.
	for flag in ["--json", "--stay-open", "--repl", "--batch-stdin", "--cmd=status"]:
		var ach: Dictionary = _TerminalMain.resolve_achievements_path(PackedStringArray([flag]))
		var cdx: Dictionary = _TerminalMain.resolve_codex_path(PackedStringArray([flag]))
		assert_eq(str(ach.get("path", "x")), "", "%s isolates achievements" % flag)
		assert_eq(str(cdx.get("path", "x")), "", "%s isolates codex" % flag)

	var ach_ov: Dictionary = _TerminalMain.resolve_achievements_path(
		PackedStringArray(["--json", "--achievements-file=/tmp/a.json"])
	)
	assert_eq(str(ach_ov.get("path", "")), "/tmp/a.json", "explicit --achievements-file overrides --json isolation")


func test_interactive_commands_rejected_in_json_mode_without_consuming_next_request() -> void:
	var app := _make_app()
	var s := _attach_session(app)
	app.json_mode = true
	app.stay_open = true
	app.io.scripted = [
		'{"id": 1, "cmd": "new"}',
		'{"id": 2, "cmd": "go"}',
		'{"id": 3, "cmd": "help status"}',
		'{"id": 4, "cmd": "quit"}',
	]
	app.io.scripted_only = true
	app.run()

	# Expect: ready + 4 results (new, go, help status, quit) + bye = 6 lines.
	assert_eq(app.io.captured.size(), 6, "all queued NDJSON requests answered without being swallowed")
	assert_eq(app.session, s, "rejected interactive 'new' did not replace active session")

	var frames: Array[Dictionary] = []
	for raw in app.io.captured:
		var jp := JSON.new()
		assert_eq(jp.parse(raw), OK, "valid JSON line: %s" % raw)
		frames.append(jp.data as Dictionary)

	assert_eq(int(frames[0].get("protocol_version", 0)), 1, "ready reports protocol_version=1")

	var r_new: Dictionary = frames[1]
	assert_eq(int(r_new.get("id", 0)), 1)
	assert_false(bool(r_new.get("ok", true)), "bare 'new' rejected in --json mode")
	assert_true(str(r_new.get("error", "")).begins_with("interactive_input_required:"), "structured interactive error")
	assert_true(r_new.get("data") is Dictionary, "interactive error provides structured data")
	assert_true(str((r_new.get("data") as Dictionary).get("interactive_prompt", "")) != "", "prompt captured")

	var r_go: Dictionary = frames[2]
	assert_eq(int(r_go.get("id", 0)), 2)
	assert_false(bool(r_go.get("ok", true)), "bare 'go' picker rejected in --json mode")
	assert_true(str(r_go.get("error", "")).begins_with("interactive_input_required:"), "picker error prefix")
	var go_data: Dictionary = r_go.get("data") as Dictionary
	assert_true(str(go_data.get("interactive_prompt", "")).contains("Pick"), "picker prompt preserved")
	assert_true(go_data.has("options") and not Array(go_data.get("options", [])).is_empty(), "picker options captured")

	var r_help: Dictionary = frames[3]
	assert_eq(int(r_help.get("id", 0)), 3, "next request id=3 survived intact")
	assert_true(bool(r_help.get("ok", false)), "next request executed cleanly after interactive rejection")
	assert_eq(str(frames[5].get("type", "")), "bye", "clean shutdown")


func test_non_first_line_errors_and_cancelled_and_startup_error_payload() -> void:
	var app := _make_app()
	var _s := _attach_session(app)

	# Simulate a Codex notice on line 0 followed by "Unknown Codex book ..." on line 1.
	app.codex_store.load_notice = "Profile loaded in memory."
	var bad_book: Dictionary = app.execute_json("codex nonexistent_book", true, 55)
	assert_false(bool(bad_book.get("ok", true)), "non-first-line Unknown error sets ok=false")
	assert_true(str(bad_book.get("error", "")).contains("Unknown Codex book"), "error captures failing line")

	# Direct build_response check for trailing "Cancelled." after multi-line preview.
	var proto := TerminalJson.new()
	proto.reset()
	proto.record_dispatch("breakthrough", [])
	var cancelled: Dictionary = proto.build_response(
		"breakthrough",
		PackedStringArray(["Heavenly Tribulation Preview:", "  Estimated survival: 40%", "Cancelled."]),
		app.session,
		app.gd,
		app.llm,
		app.store,
		TerminalApp.HELP,
		true,
		56
	)
	assert_false(bool(cancelled.get("ok", true)), "trailing Cancelled. sets ok=false")
	assert_eq(str(cancelled.get("error", "")), "Cancelled.", "Cancelled. recorded as error")

	var startup_err: Dictionary = TerminalJson.startup_error_payload("--seed: expected an integer")
	assert_eq(str(startup_err.get("type", "")), "error")
	assert_eq(int(startup_err.get("protocol_version", 0)), 1)
	assert_false(bool(startup_err.get("ok", true)))
	assert_eq(str(startup_err.get("error", "")), "--seed: expected an integer")


func test_stdin_long_line_boundaries_and_consecutive_blanks_in_protocol_mode() -> void:
	var reads: Array = [
		["x".repeat(4095), 0],
		["_posix_tail", 0],
		["y".repeat(4093), 0],
		["_utf8_tail", 0],
		["z".repeat(4096), 0],
		["", 0],
		["", 0],
		["", 0],
		["", 0],
		["", 0],
		["", 0],
		['{"id": 7, "cmd": "status"}', 0],
	]
	var state := {"now": 0, "i": 0}
	var io := TerminalIO.new()
	io.json_mode = true
	io.protocol_mode = true
	io.clock = func() -> int: return state.now
	io.reader = func(_size: int) -> String:
		if state.i >= reads.size():
			return ""
		var r: Array = reads[state.i]
		state.i += 1
		state.now += int(r[1])
		return str(r[0])

	assert_eq(io.read_line(), "x".repeat(4095) + "_posix_tail", "4095-byte POSIX fgets chunk joins cleanly")
	assert_eq(io.read_line(), "y".repeat(4093) + "_utf8_tail", "4093-byte UTF-8 boundary chunk joins cleanly")
	assert_eq(io.read_line(), "z".repeat(4096), "exact 4096-byte line followed by empty newline chunk completes cleanly")

	# 5 consecutive instant blank lines must NOT close --stay-open early.
	for bi in 5:
		assert_eq(io.read_line(), "", "blank line %d does not trigger premature EOF" % bi)
	assert_eq(io.read_line(), '{"id": 7, "cmd": "status"}', "command after consecutive blanks still read")

	# Subsequent stream exhaustion eventually returns null (EOF).
	var got_eof: bool = false
	for _k in 64:
		if io.read_line() == null:
			got_eof = true
			break
	assert_true(got_eof, "exhausted stdin reaches clean EOF")


func test_snapshot_save_load_list_drop_clear_and_in_place_rewind() -> void:
	var app := _make_app()

	# Error checks before an active session exists.
	var no_sess_save: Dictionary = app.execute_json("snapshot save s0", true, 1)
	assert_false(bool(no_sess_save.get("ok", true)), "snapshot save fails without session")
	assert_true(str(no_sess_save.get("error", "")).contains("No active session"), "clear error when no session")

	var bad_sub: Dictionary = app.execute_json("snapshot bogus", true, 2)
	assert_false(bool(bad_sub.get("ok", true)), "unknown snapshot subcommand fails")

	var missing_name: Dictionary = app.execute_json("snapshot save", true, 3)
	assert_false(bool(missing_name.get("ok", true)), "missing snapshot name fails")

	var empty_list: Dictionary = app.execute_json("snapshot list", true, 4)
	assert_true(bool(empty_list.get("ok", false)), "snapshot list succeeds when empty")
	assert_eq(int((empty_list.get("data") as Dictionary).get("count", -1)), 0, "empty snapshot count is 0")

	var s := _attach_session(app)
	var orig_year: int = s.year
	var orig_season: int = s.season
	var orig_abs: int = s.season_index()
	var orig_tu_vi: float = s.player.tu_vi
	var orig_rng: int = s.rng.state

	# Save checkpoint s0.
	var sv0: Dictionary = app.execute_json("snapshot save s0", true, 10)
	assert_true(bool(sv0.get("ok", false)), "snapshot save s0 ok")
	var sv0_data: Dictionary = sv0.get("data") as Dictionary
	assert_eq(str(sv0_data.get("name", "")), "s0", "saved snapshot name matches")
	assert_eq(int(sv0_data.get("season", -1)), orig_season, "saved season matches")
	assert_eq(int(sv0_data.get("count", 0)), 1, "snapshot count is 1")

	# Advance world state, then save s1.
	var adv: Dictionary = app.execute_json("cul 2", true, 11)
	assert_true(bool(adv.get("ok", false)), "cul 2 ok")
	assert_true(s.season_index() > orig_abs, "season advanced past saved checkpoint")

	var sv1: Dictionary = app.execute_json("snapshot save s1", true, 12)
	assert_true(bool(sv1.get("ok", false)), "snapshot save s1 ok")
	assert_eq(int((sv1.get("data") as Dictionary).get("count", 0)), 2, "snapshot count is 2")

	var ls_res: Dictionary = app.execute_json("snapshot list", true, 13)
	assert_true(bool(ls_res.get("ok", false)), "snapshot list ok")
	var ls_items: Array = Array((ls_res.get("data") as Dictionary).get("snapshots", []))
	assert_eq(ls_items.size(), 2, "two snapshots listed")
	assert_eq(str((ls_items[0] as Dictionary).get("name", "")), "s0", "snapshots sorted alphabetically")
	assert_eq(str((ls_items[1] as Dictionary).get("name", "")), "s1", "second snapshot is s1")

	# Rewind in-place to s0.
	var ld0: Dictionary = app.execute_json("snapshot load s0", true, 14)
	assert_true(bool(ld0.get("ok", false)), "snapshot load s0 ok")
	assert_eq(app.session, s, "snapshot load restores active GameSession in-place")
	assert_eq(s.year, orig_year, "year rewound to s0")
	assert_eq(s.season, orig_season, "season rewound to s0")
	assert_eq(s.season_index(), orig_abs, "abs_season rewound to s0")
	assert_near(s.player.tu_vi, orig_tu_vi, 0.001, "tu_vi rewound to s0")
	assert_eq(s.rng.state, orig_rng, "rng.state rewound to s0")

	# Mutate again and rewind to s0 a second time to verify snapshot immutability.
	assert_true(bool(app.execute_json("cul 1", true, 15).get("ok", false)), "second cul 1 ok")
	assert_true(s.season_index() > orig_abs, "season advanced after first rewind")
	assert_true(bool(app.execute_json("snapshot load s0", true, 16).get("ok", false)), "second rewind to s0 ok")
	assert_eq(s.season_index(), orig_abs, "second rewind restores exact s0 abs_season")
	assert_eq(s.rng.state, orig_rng, "second rewind restores exact s0 rng.state")

	# Drop and clear.
	var miss_load: Dictionary = app.execute_json("snapshot load nonexistent", true, 17)
	assert_false(bool(miss_load.get("ok", true)), "loading nonexistent snapshot fails")
	var drop1: Dictionary = app.execute_json("snapshot drop s1", true, 18)
	assert_true(bool(drop1.get("ok", false)), "snapshot drop s1 ok")
	assert_eq(int((drop1.get("data") as Dictionary).get("count", -1)), 1, "one snapshot remains after drop")
	assert_false(bool(app.execute_json("snapshot load s1", true, 19).get("ok", true)), "dropped s1 can no longer be loaded")
	var clr: Dictionary = app.execute_json("snapshot clear", true, 20)
	assert_true(bool(clr.get("ok", false)), "snapshot clear ok")
	assert_eq(int((clr.get("data") as Dictionary).get("count", -1)), 0, "snapshot count is 0 after clear")

	# Plain-text mode round-trip.
	app.json_mode = false
	app.io.json_mode = false
	app.execute("snapshot save plain0")
	app.execute("cul 1")
	assert_true(s.season_index() > orig_abs, "plain-text cul 1 advanced season")
	app.execute("snapshot load plain0")
	assert_eq(s.season_index(), orig_abs, "plain-text snapshot load rewound season")


func test_query_list_and_read_only_game_query_methods_with_zero_mutation() -> void:
	var app := _make_app()

	# query list works even without an active session.
	var qlist: Dictionary = app.execute_json("query list", true, 1)
	assert_true(bool(qlist.get("ok", false)), "query list succeeds without session")
	var ql_data: Dictionary = qlist.get("data") as Dictionary
	assert_true(int(ql_data.get("count", 0)) >= 40, "query list exposes curated GameQuery catalog")
	assert_true(Array(ql_data.get("methods", [])).size() == int(ql_data.get("count", 0)), "methods array matches count")

	# Querying a method without a session fails cleanly.
	var no_sess: Dictionary = app.execute_json("query clock", true, 2)
	assert_false(bool(no_sess.get("ok", true)), "query clock fails without active session")

	var s := _attach_session(app)
	var before_digest: String = TestFixtures.state_digest(s)
	var before_rng: int = s.rng.state

	var read_only_cmds: Array[String] = [
		"query clock",
		"query GameQuery.player",
		"query character",
		"query resources",
		"query here",
		"query known_places",
		"query economy_view",
		"query rankings top",
		'query world_ledgers eras {"limit": 5}',
		"query biography",
		"query observer_world_pulse",
		"query ones_to_watch 5",
		"query breakthrough_attempt_quote",
		"query dao_do",
		"query field_plots",
		"query quests_journal",
		"query breakdown rate",
	]
	for qcmd in read_only_cmds:
		var qres: Dictionary = app.execute_json(qcmd)
		assert_true(bool(qres.get("ok", false)), "'%s' ok" % qcmd)
		assert_true(qres.get("data") != null, "'%s' returned non-null structured data" % qcmd)
		assert_true(str(qres.get("output", "")) != "", "'%s' returned readable summary output" % qcmd)
		var wire: String = JSON.stringify(qres)
		var jp := JSON.new()
		assert_eq(jp.parse(wire), OK, "'%s' response is strictly JSON-serializable" % qcmd)

	# Verify specific field accuracy.
	var qclk: Dictionary = app.execute_json("query clock")
	assert_eq(int((qclk.get("data") as Dictionary).get("year", -1)), s.year, "query clock year matches session")
	var qpl: Dictionary = app.execute_json("query GameQuery.player")
	assert_eq(str((qpl.get("data") as Dictionary).get("name", "")), "ProtoHero", "query GameQuery.player name matches")

	# Error cases.
	assert_false(bool(app.execute_json("query nonexistent_method").get("ok", true)), "unknown query fails")
	assert_false(bool(app.execute_json("query province").get("ok", true)), "missing required int arg fails")
	assert_false(bool(app.execute_json("query province abc").get("ok", true)), "invalid int arg fails")
	assert_false(bool(app.execute_json("query active_arcs {bad").get("ok", true)), "malformed JSON arg fails")

	# Strict read-only purity: no WorldDB or RNG mutation across all queries.
	assert_eq(s.rng.state, before_rng, "query commands did not mutate session.rng")
	assert_eq(TestFixtures.state_digest(s), before_digest, "query commands did not mutate session/WorldDB state")
