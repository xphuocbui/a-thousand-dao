class_name AppBootstrap
extends Node
## Minimal startup dispatcher (ADR-0003 decision 13a): runs before `map_screen.tscn`, UI themes, fonts, or textures
## are loaded so headless rating workers execute `RatingWorker._run()` directly from user arguments (`-- --rating-worker`)
## without touching GPU/UI resources or relying on `-s` (stripped in Godot 4.7.1 release export templates).

## Main interactive scene loaded only when not running as a rating worker. Stored as a path (never `preload`) so
## worker processes never parse or load UI scenes, themes, fonts, or textures.
const MAIN_GAME_SCENE := "res://src/ui/greybox/map_screen.tscn"
## Non-zero exit code when a process with TTD_RATING_WORKER=1 enters bootstrap without --rating-worker.
const EXIT_NESTED_WORKER := 9
## Action identifiers returned by [method resolve_action].
const ACTION_GAME := "game"
const ACTION_WORKER := "worker"
const ACTION_ABORT_NESTED := "abort_nested"

const _RatingWorker := preload("res://src/gameplay/combat/ranking/rating_worker.gd")


## Decides startup mode from [param user_args] ([method OS.get_cmdline_user_args]) and [param env_worker]
## (`OS.get_environment("TTD_RATING_WORKER")`).
static func resolve_action(user_args: PackedStringArray, env_worker: String) -> String:
	if user_args.has(RatingWorkerPool.WORKER_FLAG):
		return ACTION_WORKER
	if env_worker == "1":
		return ACTION_ABORT_NESTED
	return ACTION_GAME


func _ready() -> void:
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	var action: String = resolve_action(user_args, OS.get_environment(RatingWorkerPool.WORKER_ENV_VAR))
	if action == ACTION_WORKER:
		OS.set_environment(RatingWorkerPool.WORKER_ENV_VAR, "1")
		var code: int = _RatingWorker.run_from_args(user_args)
		get_tree().quit(code)
		return
	if action == ACTION_ABORT_NESTED:
		push_error("AppBootstrap: refused to boot %s while %s=1 without %s" % [
			MAIN_GAME_SCENE, RatingWorkerPool.WORKER_ENV_VAR, RatingWorkerPool.WORKER_FLAG
		])
		get_tree().quit(EXIT_NESTED_WORKER)
		return
	_launch_game.call_deferred()


func _launch_game() -> void:
	var err: int = get_tree().change_scene_to_file(MAIN_GAME_SCENE)
	if err != OK:
		push_error("AppBootstrap: failed to load %s (err=%d)" % [MAIN_GAME_SCENE, err])
		get_tree().quit(1)
