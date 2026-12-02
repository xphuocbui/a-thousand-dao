class_name MusicDirector
extends Node
## Paradox-style dynamic soundtrack director (System #38 Audio, `design/audio/music-direction.md`, ADR-0006).
##
## Rules implemented:
## 1. Highest-priority active pool with available tracks wins; ties broken by pool `weight`.
## 2. Non-interrupting pool changes let the current track finish, or fade over `fade_sec` if more than
##    `long_remaining_sec` remains. Pools flagged `interrupts: true` fade and switch immediately.
## 3. Per-pool shuffle memory (`min_repeat_gap`, default `5`) plus previous-pool track exclusion on switch.
## 4. Random silence gap (`gap_min_sec..gap_max_sec`) between tracks via a one-shot [Timer] + `finished`
##    signal — strictly zero `_process()` playback polling.
## 5. Uses its own private presentation-only [RandomNumberGenerator]; never touches simulation RNG.

## Emitted when a track actually starts playing (`{id, title, file, pool, ...}`).
signal track_started(track: Dictionary)
## Emitted when the active pool changes to [param pool_id].
signal pool_changed(pool_id: String)

var _catalog: AudioCatalog = null
var _music_cfg: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _player: AudioStreamPlayer = null
var _gap_timer: Timer = null
var _fade_tween: Tween = null

var _active_pool: String = ""
var _active_sect_key: String = ""
var _pending_pool: String = ""
var _pending_sect_key: String = ""
var _current_track: Dictionary = {}
var _excluded_after_switch_id: String = ""
var _pool_history: Dictionary = {}       # pool_id -> Array[String] of recent track IDs
var _disabled_pools: Dictionary = {}     # pool_id -> true
var _last_ctx: Dictionary = {}
var _paused: bool = false
var _fading_out: bool = false
var _simulated_remaining_sec: float = -1.0  # optional override for deterministic unit tests


func _init() -> void:
	name = "MusicDirector"
	_rng.seed = int(Time.get_ticks_usec()) ^ int(OS.get_process_id() * 2654435761)


func _ready() -> void:
	_ensure_nodes()


## Configures the director from [param catalog] and the `"music"` block of `audio_config.json`.
func setup(catalog: AudioCatalog, music_cfg: Dictionary = {}) -> void:
	_catalog = catalog
	_music_cfg = music_cfg.duplicate(true) if not music_cfg.is_empty() else {}
	_ensure_nodes()


## Seeds the private presentation-only RNG explicitly (used in deterministic unit tests).
func set_rng_seed(seed_value: int) -> void:
	_rng.seed = seed_value


## Overrides the computed remaining track seconds (`< 0.0` restores live [AudioStreamPlayer] timing;
## used by headless unit tests without decoded streams).
func set_simulated_remaining_sec(seconds: float) -> void:
	_simulated_remaining_sec = seconds


## Enables or disables [param pool_id] at runtime (per-pool player toggle).
func set_pool_enabled(pool_id: String, enabled: bool) -> void:
	if enabled:
		_disabled_pools.erase(pool_id)
	else:
		_disabled_pools[pool_id] = true
	if not _last_ctx.is_empty():
		evaluate_context(_last_ctx)


## Returns true if [param pool_id] is enabled.
func is_pool_enabled(pool_id: String) -> bool:
	return not _disabled_pools.has(pool_id)


## Returns the currently playing track metadata dictionary (or `{}` when silent/idle).
func current_track() -> Dictionary:
	return _current_track.duplicate(true)


## Returns the currently active pool ID (or `""` when idle).
func active_pool() -> String:
	return _active_pool


## Returns true if music playback is currently paused.
func is_paused() -> bool:
	return _paused


## Pauses or resumes music playback and any pending silence gap timer.
func set_paused(paused: bool) -> void:
	_paused = paused
	_ensure_nodes()
	if _player != null:
		_player.stream_paused = _paused
	if _gap_timer != null:
		_gap_timer.paused = _paused
	if not _paused and _active_pool != "" and not _is_playing() and (_gap_timer == null or _gap_timer.is_stopped()):
		_start_next_track(_active_pool, _active_sect_key)


## Skips the current track (or silence gap) and starts the next eligible track immediately.
func skip_track() -> void:
	_cancel_fade()
	if _gap_timer != null:
		_gap_timer.stop()
	if _player != null:
		_player.stop()
		_player.volume_db = 0.0
	if _pending_pool != "":
		_switch_pool_state(_pending_pool, _pending_sect_key)
		_pending_pool = ""
		_pending_sect_key = ""
	if _active_pool == "" and not _last_ctx.is_empty():
		var picked_pool: String = select_active_pool(_last_ctx)
		if picked_pool != "":
			_switch_pool_state(picked_pool, str(_last_ctx.get("sect_key", "")))
	if _active_pool != "" and not _paused:
		_start_next_track(_active_pool, _active_sect_key)


## Stops playback cleanly and resets active track state.
func stop_music() -> void:
	_cancel_fade()
	if _gap_timer != null:
		_gap_timer.stop()
	if _player != null:
		_player.stop()
		_player.volume_db = 0.0
	_current_track.clear()
	_pending_pool = ""
	_pending_sect_key = ""


## Selects the highest-priority enabled pool whose condition holds in [param ctx] AND which has
## at least one available track in the catalog. Breaks priority ties by pool `weight`.
func select_active_pool(ctx: Dictionary) -> String:
	if _catalog == null:
		return ""
	var pools: Dictionary = _catalog.music_pools()
	if pools.is_empty():
		return ""
	var sect_key: String = str(ctx.get("sect_key", "")).strip_edges()
	var best_priority: int = -2147483648
	var tied: Array[Dictionary] = []
	var pool_ids: Array[String] = []
	for pid in pools:
		pool_ids.append(str(pid))
	pool_ids.sort()
	for pool_id in pool_ids:
		if not is_pool_enabled(pool_id):
			continue
		var pdef: Dictionary = pools[pool_id] as Dictionary
		var cond: String = str(pdef.get("condition", "always"))
		if not _condition_matches(cond, ctx):
			continue
		var tracks: Array[Dictionary] = _catalog.tracks_for_pool(pool_id, sect_key)
		if tracks.is_empty():
			continue
		var prio: int = int(pdef.get("priority", 0))
		if prio > best_priority:
			best_priority = prio
			tied.clear()
			tied.append({"id": pool_id, "weight": maxf(0.01, float(pdef.get("weight", 1.0)))})
		elif prio == best_priority:
			tied.append({"id": pool_id, "weight": maxf(0.01, float(pdef.get("weight", 1.0)))})
	if tied.is_empty():
		return ""
	if tied.size() == 1:
		return str(tied[0]["id"])
	return _weighted_pick_id(tied)


## Picks the next track from [param pool_id] obeying `min_repeat_gap`, previous-pool exclusion,
## and per-track `weight`. Records the chosen track in recent pool history.
func pick_next_track(pool_id: String, sect_key: String = "") -> Dictionary:
	if _catalog == null or pool_id == "":
		return {}
	var tracks: Array[Dictionary] = _catalog.tracks_for_pool(pool_id, sect_key)
	if tracks.is_empty():
		return {}
	var pools: Dictionary = _catalog.music_pools()
	var pdef: Dictionary = pools.get(pool_id, {}) as Dictionary
	var default_gap: int = maxi(0, int(_music_cfg.get("default_min_repeat_gap", 5)))
	var repeat_gap: int = maxi(0, int(pdef.get("min_repeat_gap", default_gap)))
	var hist_key: String = ("%s:%s" % [pool_id, sect_key]) if pool_id == "sect_theme" else pool_id
	var history: Array = _pool_history.get(hist_key, []) as Array
	var effective_gap: int = mini(repeat_gap, maxi(0, tracks.size() - 1))
	var recent_set: Dictionary = {}
	if effective_gap > 0 and not history.is_empty():
		var start_idx: int = maxi(0, history.size() - effective_gap)
		for i in range(start_idx, history.size()):
			recent_set[str(history[i])] = true

	var candidates: Array[Dictionary] = []
	for tr_dict in tracks:
		var tid: String = str(tr_dict.get("id", ""))
		if _excluded_after_switch_id != "" and tid == _excluded_after_switch_id and tracks.size() > 1:
			continue
		if recent_set.has(tid):
			continue
		candidates.append(tr_dict)
	# Relax previous-pool exclusion if history + switch exclusion emptied the pool
	if candidates.is_empty():
		for tr_dict in tracks:
			var tid: String = str(tr_dict.get("id", ""))
			if not recent_set.has(tid):
				candidates.append(tr_dict)
	if candidates.is_empty():
		candidates = tracks

	var chosen: Dictionary = _weighted_pick_track(candidates)
	var chosen_id: String = str(chosen.get("id", ""))
	_excluded_after_switch_id = ""
	if chosen_id != "":
		var updated: Array = history.duplicate()
		updated.append(chosen_id)
		var max_keep: int = maxi(1, repeat_gap)
		while updated.size() > max_keep:
			updated.pop_front()
		_pool_history[hist_key] = updated
	return chosen.duplicate(true)


## Evaluates a new read-only presentation context [param ctx] (`in_menu`, `special_event`,
## `in_tribulation`, `in_calamity`, `at_war`, `sect_key`) and executes the appropriate pool
## transition (`idle`, `keep`, `start`, `switch_immediate`, `interrupt_fade`, `long_fade`,
## or `defer_until_end`). Returns a structured status dict for diagnostics and tests.
func evaluate_context(ctx: Dictionary) -> Dictionary:
	_last_ctx = ctx.duplicate(true)
	var sect_key: String = str(ctx.get("sect_key", "")).strip_edges()
	var target_pool: String = select_active_pool(ctx)
	if target_pool == "":
		if _is_playing():
			stop_music()
		_active_pool = ""
		_active_sect_key = ""
		return {"pool": "", "action": "idle"}

	var same_pool: bool = (target_pool == _active_pool) and (target_pool != "sect_theme" or sect_key == _active_sect_key)
	if same_pool:
		_pending_pool = ""
		_pending_sect_key = ""
		if not _is_playing() and not _paused and (_gap_timer == null or _gap_timer.is_stopped()):
			_start_next_track(_active_pool, _active_sect_key)
			return {"pool": _active_pool, "action": "start"}
		return {"pool": _active_pool, "action": "keep"}

	var pools: Dictionary = _catalog.music_pools() if _catalog != null else {}
	var target_def: Dictionary = pools.get(target_pool, {}) as Dictionary
	var interrupts: bool = bool(target_def.get("interrupts", false))
	var playing_now: bool = _is_playing()
	var long_sec: float = float(_music_cfg.get("long_remaining_sec", 60.0))
	var remaining: float = _remaining_sec()

	if not playing_now:
		_pending_pool = ""
		_pending_sect_key = ""
		_switch_pool_state(target_pool, sect_key)
		if not _paused:
			_start_next_track(_active_pool, _active_sect_key)
		return {"pool": _active_pool, "action": "switch_immediate"}

	if interrupts:
		_pending_pool = target_pool
		_pending_sect_key = sect_key
		_begin_fade_out_to_pending()
		return {"pool": target_pool, "action": "interrupt_fade"}

	if remaining > long_sec:
		_pending_pool = target_pool
		_pending_sect_key = sect_key
		_begin_fade_out_to_pending()
		return {"pool": target_pool, "action": "long_fade"}

	# Non-interrupting pool switch with <= long_remaining_sec left: let current track finish naturally.
	_pending_pool = target_pool
	_pending_sect_key = sect_key
	return {"pool": target_pool, "action": "defer_until_end"}


func _ensure_nodes() -> void:
	if _player == null:
		_player = AudioStreamPlayer.new()
		_player.name = "MusicPlayer"
		_player.bus = &"Music"
		_player.finished.connect(_on_track_finished)
		add_child(_player)
	if _gap_timer == null:
		_gap_timer = Timer.new()
		_gap_timer.name = "MusicGapTimer"
		_gap_timer.one_shot = true
		_gap_timer.timeout.connect(_on_gap_timeout)
		add_child(_gap_timer)


func _condition_matches(condition: String, ctx: Dictionary) -> bool:
	match condition:
		"always":
			return true
		"in_menu":
			return bool(ctx.get("in_menu", false))
		"special_event":
			return bool(ctx.get("special_event", false))
		"in_tribulation":
			return bool(ctx.get("in_tribulation", false))
		"in_calamity":
			return bool(ctx.get("in_calamity", false))
		"at_war":
			return bool(ctx.get("at_war", false))
		"sect_has_tracks":
			var sk: String = str(ctx.get("sect_key", "")).strip_edges()
			return sk != "" and _catalog != null and _catalog.has_sect_tracks(sk)
		_:
			return bool(ctx.get(condition, false))


func _switch_pool_state(new_pool: String, new_sect_key: String) -> void:
	var prev_id: String = str(_current_track.get("id", ""))
	if prev_id != "":
		_excluded_after_switch_id = prev_id
	var changed: bool = (_active_pool != new_pool) or (new_pool == "sect_theme" and _active_sect_key != new_sect_key)
	_active_pool = new_pool
	_active_sect_key = new_sect_key if new_pool == "sect_theme" else ""
	if changed:
		pool_changed.emit(_active_pool)


func _start_next_track(pool_id: String, sect_key: String) -> bool:
	_ensure_nodes()
	if _catalog == null or pool_id == "":
		return false
	var tr_dict: Dictionary = pick_next_track(pool_id, sect_key)
	if tr_dict.is_empty():
		return false
	var stream: AudioStream = _catalog.load_stream(str(tr_dict.get("file", "")))
	_current_track = tr_dict
	if stream == null:
		return false
	_cancel_fade()
	if _gap_timer != null:
		_gap_timer.stop()
	_player.volume_db = 0.0
	_player.stream = stream
	_player.stream_paused = _paused
	if is_inside_tree():
		_player.play()
	track_started.emit(_current_track.duplicate(true))
	return true


func _begin_fade_out_to_pending() -> void:
	_cancel_fade()
	var fade_sec: float = maxf(0.0, float(_music_cfg.get("fade_sec", 4.0)))
	if not is_inside_tree() or _player == null or fade_sec <= 0.0:
		_complete_fade_to_pending()
		return
	_fading_out = true
	_fade_tween = create_tween()
	_fade_tween.tween_property(_player, "volume_db", AudioBusController.MIN_DB, fade_sec)
	_fade_tween.finished.connect(_complete_fade_to_pending)


func _complete_fade_to_pending() -> void:
	_fading_out = false
	_fade_tween = null
	if _player != null:
		_player.stop()
		_player.volume_db = 0.0
	var next_pool: String = _pending_pool if _pending_pool != "" else _active_pool
	var next_sect: String = _pending_sect_key if _pending_pool != "" else _active_sect_key
	_pending_pool = ""
	_pending_sect_key = ""
	if next_pool != "":
		_switch_pool_state(next_pool, next_sect)
		if not _paused:
			_start_next_track(_active_pool, _active_sect_key)


func _cancel_fade() -> void:
	_fading_out = false
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _on_track_finished() -> void:
	if _fading_out:
		return
	if _pending_pool != "":
		var next_pool: String = _pending_pool
		var next_sect: String = _pending_sect_key
		_pending_pool = ""
		_pending_sect_key = ""
		_switch_pool_state(next_pool, next_sect)
	_schedule_silence_gap()


func _schedule_silence_gap() -> void:
	_ensure_nodes()
	if _active_pool == "":
		return
	var gmin: float = maxf(0.0, float(_music_cfg.get("gap_min_sec", 4.0)))
	var gmax: float = maxf(gmin, float(_music_cfg.get("gap_max_sec", 12.0)))
	var wait_sec: float = _rng.randf_range(gmin, gmax) if gmax > gmin else gmin
	if not is_inside_tree():
		return
	if wait_sec <= 0.0:
		_on_gap_timeout()
		return
	_gap_timer.paused = _paused
	_gap_timer.start(wait_sec)


func _on_gap_timeout() -> void:
	if _paused:
		return
	if not _last_ctx.is_empty():
		var fresh_pool: String = select_active_pool(_last_ctx)
		var fresh_sect: String = str(_last_ctx.get("sect_key", "")).strip_edges()
		if fresh_pool == "":
			_active_pool = ""
			_active_sect_key = ""
			return
		if fresh_pool != _active_pool or (fresh_pool == "sect_theme" and fresh_sect != _active_sect_key):
			_switch_pool_state(fresh_pool, fresh_sect)
	if _active_pool != "":
		_start_next_track(_active_pool, _active_sect_key)


func _is_playing() -> bool:
	if _simulated_remaining_sec >= 0.0:
		return true
	return _player != null and _player.playing


func _remaining_sec() -> float:
	if _simulated_remaining_sec >= 0.0:
		return _simulated_remaining_sec
	if _player == null or not _player.playing or _player.stream == null:
		return 0.0
	var total: float = _player.stream.get_length()
	if total <= 0.0:
		return 0.0
	return maxf(0.0, total - _player.get_playback_position())


func _weighted_pick_id(entries: Array[Dictionary]) -> String:
	var total: float = 0.0
	for e in entries:
		total += maxf(0.01, float(e.get("weight", 1.0)))
	var roll: float = _rng.randf() * total
	var acc: float = 0.0
	for e in entries:
		acc += maxf(0.01, float(e.get("weight", 1.0)))
		if roll <= acc:
			return str(e.get("id", ""))
	return str(entries[-1].get("id", ""))


func _weighted_pick_track(tracks: Array[Dictionary]) -> Dictionary:
	if tracks.size() == 1:
		return tracks[0]
	var total: float = 0.0
	for tr_dict in tracks:
		total += maxf(0.01, float(tr_dict.get("weight", 1.0)))
	var roll: float = _rng.randf() * total
	var acc: float = 0.0
	for tr_dict in tracks:
		acc += maxf(0.01, float(tr_dict.get("weight", 1.0)))
		if roll <= acc:
			return tr_dict
	return tracks[-1]
