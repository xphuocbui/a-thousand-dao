extends SceneTree
## Entry point of the debug terminal (runs headless in the console build of Godot):


func _init() -> void:
	quit(run(OS.get_cmdline_user_args()))


## Runs the terminal with [param args] (the user args) until it exits; returns the exit code. Static so the release
static func run(args: PackedStringArray) -> int:
	# Emit structured NDJSON responses (one JSON object per event/command), suppressing ANSI and borders.
	var json_mode: bool = args.has("--json")
	# Keep reading newline-delimited commands (plain or JSON) from stdin on one live world until quit/EOF.
	var stay_open: bool = args.has("--stay-open") or args.has("--repl") or args.has("--batch-stdin")
	var data_dir: String = GameData.DEFAULT_DIR
	var dd: int = args.find("--data-dir")
	if dd != -1:
		if dd + 1 >= args.size():
			return _startup_error("--data-dir: missing directory path", json_mode)
		data_dir = args[dd + 1]
	var gd := GameData.load_from(data_dir)
	if not gd.registry.errors.is_empty():
		var err_msgs: PackedStringArray = PackedStringArray()
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
			err_msgs.append("DATA ERROR: " + str(e))
		if json_mode:
			print(JSON.stringify(TerminalJson.startup_error_payload("; ".join(err_msgs))))
		return 1
	var has_overrides: bool = false
	var applied_overrides: Array[String] = []
	for ai in args.size():
		if args[ai] == "--set":
			if ai + 1 >= args.size():
				return _startup_error("--set: missing file.key=value", json_mode)
			var err: String = apply_override(gd, args[ai + 1], json_mode)
			if err != "":
				return _startup_error("--set %s: %s" % [args[ai + 1], err], json_mode)
			has_overrides = true
			applied_overrides.append(args[ai + 1])
		elif args[ai].begins_with("--set="):
			var spec_val: String = args[ai].substr("--set=".length())
			if spec_val == "":
				return _startup_error("--set: missing file.key=value", json_mode)
			var err_eq: String = apply_override(gd, spec_val, json_mode)
			if err_eq != "":
				return _startup_error("--set %s: %s" % [spec_val, err_eq], json_mode)
			has_overrides = true
			applied_overrides.append(spec_val)
	# Rebuild all 10 GameData indexes after pre-session overrides, then seal read-only before handoff (ADR-0012).
	gd.setup(gd.registry)
	gd.freeze()
	var io := TerminalIO.new()
	# Colour by default when stdout is an interactive console (unless NO_COLOR or TERM=dumb);
	# explicit --color / --no-color resolved in CLI order (last flag wins). --json always disables colour & echo.
	var stdout_tty: bool = OS.get_stdout_type() == OS.STD_HANDLE_CONSOLE
	var env_no_color: bool = OS.get_environment("NO_COLOR") != "" or OS.get_environment("TERM").to_lower() == "dumb"
	var use_color: bool = stdout_tty and not env_no_color
	for a in args:
		if a == "--color":
			use_color = true
		elif a == "--no-color":
			use_color = false
	io.json_mode = json_mode
	io.protocol_mode = json_mode or stay_open
	io.color = false if (json_mode or stay_open) else use_color
	# Echo input when it does not come from an interactive console (pipes, files), except in --json or --stay-open.
	io.echo = false if json_mode else (args.has("--echo") or (not stay_open and OS.get_stdin_type() != OS.STD_HANDLE_CONSOLE))
	var llm := LlmService.new(gd)
	# --no-llm and --llm-url/--llm-model affect this run only (user config untouched), applied in CLI order.
	var ai_llm: int = 0
	while ai_llm < args.size():
		var flag: String = args[ai_llm]
		if flag == "--no-llm":
			llm.enabled = false
		elif flag == "--llm-url":
			if ai_llm + 1 >= args.size():
				return _startup_error("--llm-url: missing URL", json_mode)
			llm.client.base_url = args[ai_llm + 1]
			llm.enabled = true
			ai_llm += 1
		elif flag == "--llm-model":
			if ai_llm + 1 >= args.size():
				return _startup_error("--llm-model: missing model name", json_mode)
			llm.client.model = args[ai_llm + 1]
			ai_llm += 1
		ai_llm += 1
	var app := TerminalApp.new(gd, llm, io)
	app.force_cheated = has_overrides
	app.json_mode = json_mode
	app.stay_open = stay_open
	app.cli_overrides = applied_overrides
	# Achievements persist for real play; automated/scripted runs keep them in memory so
	# tests never write into the player's record. --achievements-file overrides either way.
	var ach_res: Dictionary = resolve_achievements_path(args)
	if not bool(ach_res.get("ok", false)):
		return _startup_error(str(ach_res.get("error", "--achievements-file: missing file path")), json_mode)
	app.achievements = Achievements.new(gd, AchievementStore.new(str(ach_res.get("path", ""))))
	# Codex persists for real play; automated/scripted runs isolate to "" unless --codex-file is passed.
	var codex_res: Dictionary = resolve_codex_path(args)
	if not bool(codex_res.get("ok", false)):
		return _startup_error(str(codex_res.get("error", "--codex-file: missing file path")), json_mode)
	app.codex_store = CodexStore.new(str(codex_res.get("path", "")))
	var seed_res: Dictionary = _parse_seed_arg(args)
	if not bool(seed_res.get("ok", false)):
		return _startup_error(str(seed_res.get("error", "--seed: expected an integer")), json_mode)
	if bool(seed_res.get("has_seed", false)):
		app.next_seed = int(seed_res.get("seed", 0))
	var cmd_res: Dictionary = parse_command_args(args, io)
	if not bool(cmd_res.get("ok", false)):
		return _startup_error(str(cmd_res.get("error", "Invalid --commands/--cmd argument")), json_mode)
	if bool(cmd_res.get("had_file", false)) and not json_mode and not stay_open:
		io.echo = true
	if stay_open:
		io.scripted_only = false
	elif args.has("--exit-after-commands") or bool(cmd_res.get("had_inline", false)):
		io.scripted_only = true
	app.run()
	if app.session != null:
		app.session.shutdown()  # a season batch may still run on its background thread
	return 0


## Emits a startup error to stderr and (under [code]--json[/code]) a structured JSON error frame to stdout.
static func _startup_error(msg: String, json_mode: bool) -> int:
	printerr(msg)
	if json_mode:
		print(JSON.stringify(TerminalJson.startup_error_payload(msg)))
	return 1


static func _parse_seed_arg(args: PackedStringArray) -> Dictionary:
	var has_seed: bool = false
	var val: int = 0
	var idx: int = 0
	while idx < args.size():
		var a: String = args[idx]
		if a == "--seed":
			if idx + 1 >= args.size() or not args[idx + 1].strip_edges().is_valid_int():
				return {"ok": false, "has_seed": false, "seed": 0, "error": "--seed: expected an integer"}
			has_seed = true
			val = int(args[idx + 1].strip_edges())
			idx += 1
		elif a.begins_with("--seed="):
			var raw: String = a.substr("--seed=".length()).strip_edges()
			if not raw.is_valid_int():
				return {"ok": false, "has_seed": false, "seed": 0, "error": "--seed: expected an integer"}
			has_seed = true
			val = int(raw)
		idx += 1
	return {"ok": true, "has_seed": has_seed, "seed": val, "error": ""}


static func _looks_like_file_path(val: String) -> bool:
	return (
		val.begins_with("res://")
		or val.begins_with("user://")
		or val.ends_with(".txt")
		or val.ends_with(".cmd")
		or val.contains("/")
		or val.contains("\\")
	)


## Parses [code]--commands <file|cmd1; cmd2>[/code], [code]--commands=<...>[/code], and repeatable
## [code]--cmd <command>[/code] / [code]--cmd=<command>[/code] flags in CLI order into [param io].
static func parse_command_args(args: PackedStringArray, io: TerminalIO) -> Dictionary:
	var had_file: bool = false
	var had_inline: bool = false
	var queued: int = 0
	var idx: int = 0
	while idx < args.size():
		var a: String = args[idx]
		if a == "--commands" or a.begins_with("--commands="):
			var val: String = ""
			if a == "--commands":
				if idx + 1 >= args.size():
					return {"ok": false, "error": "--commands: missing file path or command list", "had_file": had_file, "had_inline": had_inline, "queued": queued}
				val = args[idx + 1]
				idx += 1
			else:
				val = a.substr("--commands=".length())
			if val.strip_edges() == "":
				return {"ok": false, "error": "--commands: missing file path or command list", "had_file": had_file, "had_inline": had_inline, "queued": queued}
			if FileAccess.file_exists(val):
				var before_sz: int = io.scripted.size()
				if not io.queue_file(val):
					return {"ok": false, "error": "Cannot read command file %s" % val, "had_file": had_file, "had_inline": had_inline, "queued": queued}
				had_file = true
				queued += io.scripted.size() - before_sz
			elif val.contains(";"):
				had_inline = true
				queued += io.queue_inline_commands(val)
			elif _looks_like_file_path(val):
				return {"ok": false, "error": "Cannot read command file %s" % val, "had_file": had_file, "had_inline": had_inline, "queued": queued}
			else:
				had_inline = true
				if io.queue_command(val):
					queued += 1
		elif a == "--cmd" or a.begins_with("--cmd="):
			var cval: String = ""
			if a == "--cmd":
				if idx + 1 >= args.size():
					return {"ok": false, "error": "--cmd: missing command", "had_file": had_file, "had_inline": had_inline, "queued": queued}
				cval = args[idx + 1]
				idx += 1
			else:
				cval = a.substr("--cmd=".length())
			if cval.strip_edges() == "":
				return {"ok": false, "error": "--cmd: missing command", "had_file": had_file, "had_inline": had_inline, "queued": queued}
			had_inline = true
			if io.queue_command(cval):
				queued += 1
		idx += 1
	return {"ok": true, "error": "", "had_file": had_file, "had_inline": had_inline, "queued": queued}


static func _is_automated_terminal_args(args: PackedStringArray) -> bool:
	if AchievementStore.is_test_run_args(args):
		return true
	for a in args:
		if a in ["--json", "--stay-open", "--repl", "--batch-stdin", "--cmd"] or a.begins_with("--cmd="):
			return true
	return false


## Resolves the achievements store path from CLI [param args] using the unified precedence
static func resolve_achievements_path(args: PackedStringArray) -> Dictionary:
	var has_explicit: bool = false
	for a in args:
		if a == "--achievements-file" or a.begins_with("--achievements-file="):
			has_explicit = true
			break
	var res: Dictionary = AchievementStore.resolve_path_from_args(args)
	if bool(res.get("ok", false)) and not has_explicit and _is_automated_terminal_args(args):
		return {"ok": true, "path": "", "error": ""}
	return res


## Resolves the codex store path from CLI [param args]: `--codex-file <path>` (or `=<path>`)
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
	if _is_automated_terminal_args(args):
		return {"ok": true, "path": "", "error": ""}
	return {"ok": true, "path": "user://codex.json", "error": ""}


## Applies one "--set file.key.path=value" override to [param gd]'s loaded data, in memory only (the files are never
static func apply_override(gd: GameData, spec: String, quiet: bool = false) -> String:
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
	gd.registry.mark_mutated()
	(node as Dictionary)[last] = parsed
	if not quiet:
		print("data override (this run only): %s = %s" % [key_path, str(parsed)])
	return ""
