extends SceneTree
## Entry point of the debug terminal (runs headless in the console build of Godot):
##
##   Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://src/debug_terminal/terminal_main.gd
##       [-- --seed N] [--color | --no-color] [--echo] [--commands file.txt] [--exit-after-commands]
##          [--data-dir path]            (default res://assets/data; injectable for tests)
##          [--no-llm] [--llm-url http://localhost:18080] [--llm-model name]
##          [--achievements-file path]   (default user://achievements.json; memory only with --commands)
##          [--codex-file path]          (default user://codex.json; memory only with --commands)
##          [--set file.key.path=value ...]   (in-memory data overrides for this run only, e.g.
##           --set combat_rankings.enabled=true --set combat_rules.fight_engine.enabled=true)
##
## tools/debug-terminal.sh and tools/debug-terminal.bat wrap this command.


func _init() -> void:
	quit(run(OS.get_cmdline_user_args()))


## Runs the terminal with [param args] (the user args) until it exits; returns the exit code. Static so the release
## bench export can run it too (tests/performance/combat/combat_bench.gd --terminal).
static func run(args: PackedStringArray) -> int:
	var data_dir: String = GameData.DEFAULT_DIR
	var dd: int = args.find("--data-dir")
	if dd != -1:
		if dd + 1 >= args.size():
			printerr("--data-dir: missing directory path")
			return 1
		data_dir = args[dd + 1]
	var gd := GameData.load_from(data_dir)
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + e)
		return 1
	var has_overrides: bool = false
	for ai in args.size():
		if args[ai] == "--set":
			if ai + 1 >= args.size():
				printerr("--set: missing file.key=value")
				return 1
			var err: String = apply_override(gd, args[ai + 1])
			if err != "":
				printerr("--set %s: %s" % [args[ai + 1], err])
				return 1
			has_overrides = true
		elif args[ai].begins_with("--set="):
			var spec_val: String = args[ai].substr("--set=".length())
			if spec_val == "":
				printerr("--set: missing file.key=value")
				return 1
			var err_eq: String = apply_override(gd, spec_val)
			if err_eq != "":
				printerr("--set %s: %s" % [spec_val, err_eq])
				return 1
			has_overrides = true
	# Rebuild all 10 GameData indexes after pre-session overrides, then seal read-only before handoff (ADR-0012).
	gd.setup(gd.registry)
	gd.freeze()
	var io := TerminalIO.new()
	# Colour by default when stdout is an interactive console (unless NO_COLOR or TERM=dumb);
	# explicit --color / --no-color resolved in CLI order (last flag wins).
	var stdout_tty: bool = OS.get_stdout_type() == OS.STD_HANDLE_CONSOLE
	var env_no_color: bool = OS.get_environment("NO_COLOR") != "" or OS.get_environment("TERM").to_lower() == "dumb"
	var use_color: bool = stdout_tty and not env_no_color
	for a in args:
		if a == "--color":
			use_color = true
		elif a == "--no-color":
			use_color = false
	io.color = use_color
	# Echo input when it does not come from an interactive console (pipes, files).
	io.echo = args.has("--echo") or OS.get_stdin_type() != OS.STD_HANDLE_CONSOLE
	var llm := LlmService.new(gd)
	# --no-llm and --llm-url/--llm-model affect this run only (user config untouched), applied in CLI order.
	var ai_llm: int = 0
	while ai_llm < args.size():
		var flag: String = args[ai_llm]
		if flag == "--no-llm":
			llm.enabled = false
		elif flag == "--llm-url":
			if ai_llm + 1 >= args.size():
				printerr("--llm-url: missing URL")
				return 1
			llm.client.base_url = args[ai_llm + 1]
			llm.enabled = true
			ai_llm += 1
		elif flag == "--llm-model":
			if ai_llm + 1 >= args.size():
				printerr("--llm-model: missing model name")
				return 1
			llm.client.model = args[ai_llm + 1]
			ai_llm += 1
		ai_llm += 1
	var app := TerminalApp.new(gd, llm, io)
	app.force_cheated = has_overrides
	# Achievements persist for real play; automated/scripted runs keep them in memory so
	# tests never write into the player's record. --achievements-file overrides either way.
	var ach_res: Dictionary = resolve_achievements_path(args)
	if not bool(ach_res.get("ok", false)):
		printerr(str(ach_res.get("error", "--achievements-file: missing file path")))
		return 1
	app.achievements = Achievements.new(gd, AchievementStore.new(str(ach_res.get("path", ""))))
	# Codex persists for real play; automated/scripted runs isolate to "" unless --codex-file is passed.
	var codex_res: Dictionary = resolve_codex_path(args)
	if not bool(codex_res.get("ok", false)):
		printerr(str(codex_res.get("error", "--codex-file: missing file path")))
		return 1
	app.codex_store = CodexStore.new(str(codex_res.get("path", "")))
	var i: int = args.find("--seed")
	if i != -1:
		if i + 1 >= args.size() or not args[i + 1].strip_edges().is_valid_int():
			printerr("--seed: expected an integer")
			return 1
		app.next_seed = int(args[i + 1].strip_edges())
	var c: int = args.find("--commands")
	if c != -1:
		if c + 1 >= args.size():
			printerr("--commands: missing file path")
			return 1
		if not io.queue_file(args[c + 1]):
			printerr("Cannot read command file %s" % args[c + 1])
			return 1
		io.echo = true
	if args.has("--exit-after-commands"):
		io.scripted_only = true
	app.run()
	if app.session != null:
		app.session.shutdown()   # a season batch may still run on its background thread
	return 0


## Resolves the achievements store path from CLI [param args] using the unified precedence
## shared with [MapScreen]: `--achievements-file <path>` (or `=<path>`) always wins; test-run
## flags (`--commands`, `--demo`, `--shot-and-quit`, `--windowed-run`) isolate to `""`; normal
## launches resolve to `"user://achievements.json"`. Returns `{ok, path, error}`.
static func resolve_achievements_path(args: PackedStringArray) -> Dictionary:
	return AchievementStore.resolve_path_from_args(args)


## Resolves the codex store path from CLI [param args]: `--codex-file <path>` (or `=<path>`)
## always wins; test-run flags (`--commands`, `--demo`, `--shot-and-quit`, `--windowed-run`)
## isolate to `""`; normal launches resolve to `"user://codex.json"`. Returns `{ok, path, error}`.
static func resolve_codex_path(args: PackedStringArray) -> Dictionary:
	var has_flag: bool = false
	var custom: String = ""
	var i: int = 0
	while i < args.size():
		var a: String = args[i]
		if a.begins_with("--codex-file="):
			has_flag = true
			var val: String = a.substr("--codex-file=".length()).strip_edges()
			if val == "":
				return {"ok": false, "path": "", "error": "--codex-file: missing file path"}
			custom = val
		elif a == "--codex-file":
			has_flag = true
			if i + 1 >= args.size():
				return {"ok": false, "path": "", "error": "--codex-file: missing file path"}
			var next_val: String = args[i + 1].strip_edges()
			if next_val == "" or next_val.begins_with("--"):
				return {"ok": false, "path": "", "error": "--codex-file: missing file path"}
			custom = next_val
			i += 1
		i += 1
	if has_flag:
		return {"ok": true, "path": custom, "error": ""}
	if AchievementStore.is_test_run_args(args):
		return {"ok": true, "path": "", "error": ""}
	return {"ok": true, "path": "user://codex.json", "error": ""}


## Applies one "--set file.key.path=value" override to [param gd]'s loaded data, in memory only (the files are never
## written). The value is parsed as JSON (true, 12, 0.5, "text", [1, 2]); a bare word that is not JSON is accepted as
## a string only when the existing key holds a string or null. Validates value type against the existing key and
## pure-JSON safety (ADR-0012). Returns "" or the reason it was refused.
static func apply_override(gd: GameData, spec: String) -> String:
	if gd == null or gd.registry == null:
		return "missing game data"
	if gd.is_frozen() or gd.registry.is_frozen():
		return "game data is frozen"
	var eq: int = spec.find("=")
	if eq <= 0:
		return "expected file.key=value"
	var key_path: String = spec.substr(0, eq)
	var path: PackedStringArray = key_path.split(".")
	if path.size() < 2:
		return "expected file.key=value"
	if not gd.registry.has_file(path[0]):
		return "no data file %s" % path[0]
	var node: Variant = gd.registry.get_file(path[0])
	if not (node is Dictionary):
		return "no data file %s" % path[0]
	for k in range(1, path.size() - 1):
		if not (node is Dictionary) or not (node as Dictionary).has(path[k]):
			return "no key %s" % ".".join(path.slice(0, k + 1))
		node = (node as Dictionary)[path[k]]
	var last: String = path[path.size() - 1]
	if not (node is Dictionary) or not (node as Dictionary).has(last):
		return "no key %s" % key_path
	var raw: String = spec.substr(eq + 1)
	var j := JSON.new()
	var parsed: Variant
	if j.parse(raw) == OK:
		parsed = j.data
	else:
		parsed = raw
	var existing: Variant = (node as Dictionary)[last]
	var et: int = typeof(existing)
	var nt: int = typeof(parsed)
	if et != TYPE_NIL:
		var numeric_ok: bool = (et == TYPE_INT or et == TYPE_FLOAT) and (nt == TYPE_INT or nt == TYPE_FLOAT)
		if not numeric_ok and et != nt:
			return "type mismatch for %s (expected %s, got %s)" % [key_path, type_string(et), type_string(nt)]
	var json_err: String = DataRegistry.validate_json_value(parsed, key_path)
	if json_err != "":
		return json_err
	(node as Dictionary)[last] = parsed
	print("data override (this run only): %s = %s" % [key_path, str(parsed)])
	return ""
