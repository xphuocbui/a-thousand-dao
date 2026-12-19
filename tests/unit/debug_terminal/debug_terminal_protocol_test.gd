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
