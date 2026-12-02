class_name AudioManager
extends Node
## Single Presentation-layer audio facade (System #38 Audio, ADR-0006, ADR-0012).
## Owns [AudioBusController], [AudioCatalog], [MusicDirector], and [AudioCueRouter].
## Strictly zero simulation imports, zero game-state mutation, and zero simulation RNG draws.

## Forwarded from [MusicDirector] when a music track begins playback.
signal music_track_started(track: Dictionary)
## Forwarded from [MusicDirector] when the active music pool changes.
signal music_pool_changed(pool_id: String)

## Audio bus volume/mute controller.
var bus_controller := AudioBusController.new()
## Drop-in audio file catalog & lazy stream cache.
var catalog := AudioCatalog.new()
## Dynamic soundtrack director.
var music := MusicDirector.new()
## Pooled SFX / UI / Ambience cue router.
var cues := AudioCueRouter.new()

var _audio_cfg: Dictionary = {}
var _settings: PlayerSettings = null
var _children_mounted: bool = false


func _init() -> void:
	name = "AudioManager"
	_mount_children()


func _ready() -> void:
	_mount_children()


## Configures the full audio stack from [param audio_cfg] (`gd.file("audio_config")`) and optional
## [param settings] ([PlayerSettings]), wiring live `settings.changed` updates and applying initial
## bus volumes immediately.
func configure(audio_cfg: Dictionary, settings: PlayerSettings = null, base_dir_override: String = "") -> void:
	_mount_children()
	_audio_cfg = audio_cfg.duplicate(true) if not audio_cfg.is_empty() else {}
	catalog.configure(_audio_cfg, base_dir_override)
	music.setup(catalog, _audio_cfg.get("music", {}) as Dictionary)
	cues.setup(catalog, _audio_cfg)
	_bind_settings(settings)
	if _settings != null:
		apply_settings(_settings)


## Applies all audio bus settings from [param settings] immediately.
func apply_settings(settings: PlayerSettings) -> void:
	if settings == null:
		return
	bus_controller.apply_settings(settings)


## Updates the active dynamic soundtrack context (`in_menu`, `special_event`, `in_tribulation`,
## `in_calamity`, `at_war`, `sect_key`).
func update_music_context(ctx: Dictionary) -> Dictionary:
	return music.evaluate_context(ctx)


## Plays a UI feedback cue (`button_click`, `window_open`, `window_close`, `refusal`, `save_ok`, ...).
func play_ui(cue: String) -> bool:
	return cues.play_ui(cue)


## Plays a gameplay SFX cue (`turn_settle`, `breakthrough_success`, `achievement_unlock`, ...).
func play_sfx(cue: String) -> bool:
	return cues.play_sfx(cue)


## Crossfades ambient bed to [param pool] (e.g. `"map_default"`).
func set_ambience(pool: String) -> bool:
	return cues.set_ambience(pool)


## Routes an `ADR-0006` action completion + pure-dict payload to matching SFX cues.
func on_action_result(action: String, res: Dictionary) -> Array[String]:
	return cues.on_action_result(action, res)


## Routes an array of pure-dict `ADR-0006` `result.events` payloads to matching SFX cues.
func on_session_events(events: Array) -> Array[String]:
	return cues.on_session_events(events)


## Skips the currently playing music track or silence gap.
func skip_music() -> void:
	music.skip_track()


## Pauses or resumes dynamic music playback.
func set_music_paused(paused: bool) -> void:
	music.set_paused(paused)


## Returns true when dynamic music playback is paused.
func is_music_paused() -> bool:
	return music.is_paused()


## Enables or disables a music pool at runtime.
func set_music_pool_enabled(pool_id: String, enabled: bool) -> void:
	music.set_pool_enabled(pool_id, enabled)


## Returns the currently playing track metadata dictionary (or `{}` when idle).
func current_music_track() -> Dictionary:
	return music.current_track()


## Rescans all drop-in audio folders and clears stale cached streams.
func rescan_audio() -> void:
	catalog.clear_stream_cache()
	catalog.rescan()


func _mount_children() -> void:
	if _children_mounted:
		return
	_children_mounted = true
	add_child(music)
	add_child(cues)
	music.track_started.connect(func(tr_dict: Dictionary): music_track_started.emit(tr_dict))
	music.pool_changed.connect(func(pid: String): music_pool_changed.emit(pid))


func _bind_settings(settings: PlayerSettings) -> void:
	if _settings != null and _settings != settings:
		if _settings.changed.is_connected(_on_setting_changed):
			_settings.changed.disconnect(_on_setting_changed)
	_settings = settings
	if _settings != null and not _settings.changed.is_connected(_on_setting_changed):
		_settings.changed.connect(_on_setting_changed)


func _on_setting_changed(key: String, _val: Variant) -> void:
	if key.begins_with("audio_") and _settings != null:
		apply_settings(_settings)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _settings != null and _settings.changed.is_connected(_on_setting_changed):
			_settings.changed.disconnect(_on_setting_changed)
		_settings = null
