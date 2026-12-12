class_name AudioManager
extends Node
## Single Presentation-layer audio facade (System #38 Audio, ADR-0006, ADR-0012).
## Owns [AudioBusController], [AudioCatalog], [MusicDirector], and [AudioCueRouter].
## Strictly zero simulation imports, zero game-state mutation, and zero simulation RNG draws.

## Forwarded from [MusicDirector] when a music track begins playback.
signal music_track_started(track: Dictionary)
## Forwarded from [MusicDirector] when the active music pool changes.
signal music_pool_changed(pool_id: String)

const _COMBAT_SFX_MIXER_SCRIPT_PATH: String = "res://src/ui/audio/combat_sfx_mixer.gd"

## Audio bus volume/mute controller.
var bus_controller := AudioBusController.new()
## Drop-in audio file catalog & lazy stream cache.
var catalog := AudioCatalog.new()
## Dynamic soundtrack director.
var music := MusicDirector.new()
## Pooled SFX / UI / Ambience cue router.
var cues := AudioCueRouter.new()
## Dedicated layered combat SFX mixer (mounted lazily via [method get_combat_sfx] or
## [method configure_combat_sfx] to avoid cyclic compile-time script references).
var combat_sfx: Node = null

var _audio_cfg: Dictionary = {}
var _settings: PlayerSettings = null
var _children_mounted: bool = false


func _init() -> void:
	name = "AudioManager"
	set_process(false)
	_mount_children()


func _ready() -> void:
	_mount_children()
	set_process(bus_controller.is_music_ducked())


func _process(delta: float) -> void:
	step_music_duck(delta)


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
## `in_calamity`, `at_war`, `in_fight`, `sect_key`).
func update_music_context(ctx: Dictionary) -> Dictionary:
	return music.evaluate_context(ctx)


## Triggers the Realm Breakthrough soundtrack stinger (`dawn_of_a_new_realm`) via [MusicDirector].
func trigger_breakthrough_stinger(duration_sec: float = 24.0) -> bool:
	return music.trigger_special_stinger("dawn_of_a_new_realm", duration_sec)


## Plays a UI feedback cue (`button_click`, `window_open`, `window_close`, `refusal`, `save_ok`, ...).
func play_ui(cue: String, pitch_mult: float = 1.0, volume_offset_db: float = 0.0) -> bool:
	return cues.play_ui(cue, pitch_mult, volume_offset_db)


## Plays a gameplay SFX cue (`turn_settle`, `breakthrough_success`, `achievement_unlock`, ...).
func play_sfx(cue: String, pitch_mult: float = 1.0, volume_offset_db: float = 0.0) -> bool:
	return cues.play_sfx(cue, pitch_mult, volume_offset_db)


## Crossfades ambient bed to [param pool] (e.g. `"map_default"`).
func set_ambience(pool: String) -> bool:
	return cues.set_ambience(pool)


## Smoothly attenuates or restores the active ambience bed by [param duck_db] (e.g. `-6.0 dB` during fights).
func set_ambience_duck_db(duck_db: float, fade_sec: float = 0.35) -> void:
	cues.set_ambience_duck_db(duck_db, fade_sec)


## Returns the current ambience ducking offset in decibels (`<= 0.0`).
func current_ambience_duck_db() -> float:
	return cues.current_ambience_duck_db()


## Binds UI controls under [param root] for automatic `button_click`, `tab_switch`, and `slider_tick` cues.
func bind_ui_tree(root: Node) -> void:
	cues.bind_ui_tree(root)


## Disconnects the global UI control audio binder cleanly.
func unbind_ui_tree() -> void:
	cues.unbind_ui_tree()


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


## Temporarily ducks the `"Music"` bus by [param db] (clamped to `[-12.0, 0.0]`) for
## [param duration_sec] seconds, smoothly restoring to the user's configured Music volume.
func duck_music(db: float, duration_sec: float) -> void:
	bus_controller.duck_music(db, duration_sec)
	set_process(bus_controller.is_music_ducked())


## Immediately cancels any active music ducking and restores the exact user `"Music"` bus volume.
func restore_music_duck() -> void:
	bus_controller.restore_music_duck()
	set_process(false)


## Returns the current temporary `"Music"` bus ducking offset in decibels (`<= 0.0`).
func current_music_duck_db() -> float:
	return bus_controller.current_music_duck_db()


## Advances active music ducking restoration by [param delta] seconds (callable directly in tests).
func step_music_duck(delta: float) -> void:
	bus_controller.step_duck(delta)
	if not bus_controller.is_music_ducked():
		set_process(false)


## Returns the mounted [CombatSfxMixer] child node, creating and attaching it on first access.
func get_combat_sfx() -> Node:
	if combat_sfx != null and is_instance_valid(combat_sfx):
		return combat_sfx
	if not ResourceLoader.exists(_COMBAT_SFX_MIXER_SCRIPT_PATH):
		return null
	var script_res: Resource = ResourceLoader.load(_COMBAT_SFX_MIXER_SCRIPT_PATH)
	if not (script_res is GDScript):
		return null
	var mixer_obj: Variant = (script_res as GDScript).new()
	if not (mixer_obj is Node):
		return null
	combat_sfx = mixer_obj as Node
	add_child(combat_sfx)
	return combat_sfx


## Configures the mounted [CombatSfxMixer] from [param recipes] (`sfx_recipes.json`) and optional
## [param base_dir], wiring this [AudioManager] for Tier-3 music ducking automatically.
func configure_combat_sfx(recipes: Dictionary, base_dir: String = "res://assets/audio/sfx") -> Node:
	var mixer: Node = get_combat_sfx()
	if mixer != null and mixer.has_method("configure"):
		mixer.call("configure", recipes, self, base_dir)
	return mixer


## Rescans all drop-in audio folders and clears stale cached streams.
func rescan_audio() -> void:
	catalog.clear_stream_cache()
	if music != null and is_instance_valid(music):
		music._music_stream_lru.clear()
	if cues != null and is_instance_valid(cues):
		cues._sfx_stream_lru.clear()
	catalog.rescan()
	if combat_sfx != null and is_instance_valid(combat_sfx) and combat_sfx.has_method("clear_stream_cache"):
		combat_sfx.call("clear_stream_cache")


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


func _exit_tree() -> void:
	unbind_ui_tree()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		unbind_ui_tree()
		if _settings != null and _settings.changed.is_connected(_on_setting_changed):
			_settings.changed.disconnect(_on_setting_changed)
		_settings = null
