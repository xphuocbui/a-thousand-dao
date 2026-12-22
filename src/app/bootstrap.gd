class_name AppBootstrap
extends Node
## Minimal startup dispatcher (ADR-0003 decision 13a): runs before `map_screen.tscn`, UI themes, fonts, or textures

## Main interactive scene loaded only when not running as a rating worker. Stored as a path (never `preload`) so
const MAIN_GAME_SCENE := "res://src/ui/greybox/map_screen.tscn"
## Non-zero exit code when a process with TTD_RATING_WORKER=1 enters bootstrap without --rating-worker.
const EXIT_NESTED_WORKER := 9
## User flag (`-- --world-ticker-profile`) enabling headless release-export ADR-0014 profiling.
const WORLD_PROFILE_FLAG := "--world-ticker-profile"
## Profiler helper loaded dynamically ONLY when [constant WORLD_PROFILE_FLAG] is passed (never `preload`).
const WORLD_PROFILER_SCRIPT := "res://tools/perf/world_ticker_profiler.gd"
## Export feature tag set ONLY on non-shipping headless QA presets (`[preset.2]`).
const HEADLESS_QA_FEATURE := "headless_qa"
## User flag (`-- --headless-qa=<id>` or `-- --headless-qa <id>`) dispatching allow-listed QA scripts.
const HEADLESS_QA_FLAG := "--headless-qa"
## Hard-coded allow-list of headless QA script IDs (never arbitrary paths).
const HEADLESS_QA_SCRIPTS := {
	"phase4_soak": "res://tools/qa/phase4_gate2_soak.gd",
	"fuzz_session": "res://tools/qa/fuzz_session.gd",
	"autoplay": "res://tools/balance/autoplay.gd",
	"world_ticker_profile": "res://tools/perf/world_ticker_profile.gd",
}
## Action identifiers returned by [method resolve_action].
const ACTION_GAME := "game"
const ACTION_WORKER := "worker"
const ACTION_ABORT_NESTED := "abort_nested"
const ACTION_WORLD_PROFILE := "world_profile"
const ACTION_HEADLESS_QA := "headless_qa"
const ACTION_REJECT_HEADLESS_QA := "reject_headless_qa"

const _RatingWorker := preload("res://src/gameplay/combat/ranking/rating_worker.gd")


## Returns true if [param user_args] passes `--headless-qa=<id>` or `--headless-qa`.
static func has_headless_qa_flag(user_args: PackedStringArray) -> bool:
	var eq_prefix: String = HEADLESS_QA_FLAG + "="
	for a in user_args:
		if a == HEADLESS_QA_FLAG or a.begins_with(eq_prefix):
			return true
	return false


## Extracts the allow-listed script id from `--headless-qa=<id>` or `--headless-qa <id>` (empty if missing).
static func parse_headless_qa_id(user_args: PackedStringArray) -> String:
	var eq_prefix: String = HEADLESS_QA_FLAG + "="
	for i in user_args.size():
		var a: String = user_args[i]
		if a.begins_with(eq_prefix):
			return a.substr(eq_prefix.length()).strip_edges()
		if a == HEADLESS_QA_FLAG:
			if i + 1 < user_args.size():
				var nxt: String = user_args[i + 1].strip_edges()
				if not nxt.begins_with("--"):
					return nxt
			return ""
	return ""


## Maps a headless QA id through [constant HEADLESS_QA_SCRIPTS], returning empty string for unknown ids.
static func resolve_headless_qa_script(qa_id: String) -> String:
	if HEADLESS_QA_SCRIPTS.has(qa_id):
		return str(HEADLESS_QA_SCRIPTS[qa_id])
	return ""


## Returns a copy of [param user_args] with `--headless-qa=<id>` / `--headless-qa <id>` removed.
static func strip_headless_qa_args(user_args: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	var eq_prefix: String = HEADLESS_QA_FLAG + "="
	var i: int = 0
	while i < user_args.size():
		var a: String = user_args[i]
		if a.begins_with(eq_prefix):
			i += 1
			continue
		if a == HEADLESS_QA_FLAG:
			if i + 1 < user_args.size() and not user_args[i + 1].begins_with("--"):
				i += 2
			else:
				i += 1
			continue
		out.append(a)
		i += 1
	return out


## Decides startup mode from [param user_args] ([method OS.get_cmdline_user_args]), [param env_worker],
## and whether the build carries the [constant HEADLESS_QA_FEATURE] feature tag.
static func resolve_action(
	user_args: PackedStringArray,
	env_worker: String,
	has_headless_qa_feature: bool = OS.has_feature(HEADLESS_QA_FEATURE)
) -> String:
	if user_args.has(RatingWorkerPool.WORKER_FLAG):
		return ACTION_WORKER
	if env_worker == "1":
		return ACTION_ABORT_NESTED
	if has_headless_qa_flag(user_args):
		if has_headless_qa_feature and parse_headless_qa_id(user_args) != "":
			return ACTION_HEADLESS_QA
		return ACTION_REJECT_HEADLESS_QA
	if user_args.has(WORLD_PROFILE_FLAG):
		return ACTION_WORLD_PROFILE
	return ACTION_GAME


func _ready() -> void:
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	var has_qa_feature: bool = OS.has_feature(HEADLESS_QA_FEATURE)
	var action: String = resolve_action(
		user_args,
		OS.get_environment(RatingWorkerPool.WORKER_ENV_VAR),
		has_qa_feature
	)
	if action == ACTION_WORKER:
		OS.set_environment(RatingWorkerPool.WORKER_ENV_VAR, "1")
		var code: int = _RatingWorker.run_from_args(user_args)
		get_tree().quit(code)
		return
	if action == ACTION_ABORT_NESTED:
		push_error(
			(
				"AppBootstrap: refused to boot %s while %s=1 without %s"
				% [MAIN_GAME_SCENE, RatingWorkerPool.WORKER_ENV_VAR, RatingWorkerPool.WORKER_FLAG]
			)
		)
		get_tree().quit(EXIT_NESTED_WORKER)
		return
	if action == ACTION_REJECT_HEADLESS_QA:
		if not has_qa_feature:
			printerr(
				"AppBootstrap: %s requires the '%s' export feature (disabled in shipping builds)"
				% [HEADLESS_QA_FLAG, HEADLESS_QA_FEATURE]
			)
		else:
			printerr("AppBootstrap: %s requires an allow-listed script id" % HEADLESS_QA_FLAG)
		get_tree().quit(1)
		return
	if action == ACTION_HEADLESS_QA:
		if not has_qa_feature:
			printerr("AppBootstrap: '%s' export feature is not enabled in this build" % HEADLESS_QA_FEATURE)
			get_tree().quit(1)
			return
		var qa_id: String = parse_headless_qa_id(user_args)
		var script_path: String = resolve_headless_qa_script(qa_id)
		if script_path == "":
			var allowed: Array = HEADLESS_QA_SCRIPTS.keys()
			allowed.sort()
			printerr(
				"AppBootstrap: unknown %s id '%s' (allowed: %s)"
				% [HEADLESS_QA_FLAG, qa_id, ", ".join(PackedStringArray(allowed))]
			)
			get_tree().quit(1)
			return
		if not ResourceLoader.exists(script_path):
			printerr("AppBootstrap: headless QA script %s is not packaged in this export" % script_path)
			get_tree().quit(1)
			return
		var qa_script: Script = load(script_path) as Script
		if qa_script == null:
			push_error("AppBootstrap: failed to load %s" % script_path)
			get_tree().quit(1)
			return
		var qa_args: PackedStringArray = strip_headless_qa_args(user_args)
		var ret: Variant = qa_script.call("run_from_args", qa_args)
		if typeof(ret) != TYPE_INT:
			printerr(
				"AppBootstrap: headless QA script %s did not return an int exit code from run_from_args (got type=%d)"
				% [script_path, typeof(ret)]
			)
			get_tree().quit(1)
			return
		get_tree().quit(int(ret))
		return
	if action == ACTION_WORLD_PROFILE:
		if not ResourceLoader.exists(WORLD_PROFILER_SCRIPT):
			printerr("AppBootstrap: profiler script %s is not packaged in this export" % WORLD_PROFILER_SCRIPT)
			get_tree().quit(1)
			return
		var profiler_script: Script = load(WORLD_PROFILER_SCRIPT) as Script
		if profiler_script == null:
			push_error("AppBootstrap: failed to load %s" % WORLD_PROFILER_SCRIPT)
			get_tree().quit(1)
			return
		var code: int = int(profiler_script.call("run_from_args", user_args))
		get_tree().quit(code)
		return
	_launch_game.call_deferred()


func _launch_game() -> void:
	var err: int = get_tree().change_scene_to_file(MAIN_GAME_SCENE)
	if err != OK:
		push_error("AppBootstrap: failed to load %s (err=%d)" % [MAIN_GAME_SCENE, err])
		get_tree().quit(1)
