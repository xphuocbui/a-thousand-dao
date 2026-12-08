class_name AudioCueRouter
extends Node
## Pure Presentation SFX, UI, and Ambience cue router (System #38 Audio, ADR-0006).
## Pre-allocates fixed `AudioStreamPlayer` pools (`8` SFX, `4` UI, `2` Ambience A/B crossfade)
## with strictly zero runtime node spawning, zero `_process()` polling, and zero simulation coupling.
## Silently no-ops with zero errors when a cue has no dropped-in audio files yet.

const DEFAULT_SFX_POOL_SIZE: int = 8
const DEFAULT_UI_POOL_SIZE: int = 4
const DEFAULT_AMBIENCE_FADE_SEC: float = 2.5
const DEFAULT_AMBIENCE_ROTATE_SEC: float = 120.0
const MAX_AMBIENCE_VOLUME_DB: float = 6.0

var _catalog: AudioCatalog = null
var _cfg: Dictionary = {}
var _rng := RandomNumberGenerator.new()

var _sfx_pool: Array[AudioStreamPlayer] = []
var _ui_pool: Array[AudioStreamPlayer] = []
var _ambience_players: Array[AudioStreamPlayer] = []
var _ambience_rotate_timer: Timer = null
var _sfx_cursor: int = 0
var _ui_cursor: int = 0
var _ambience_active_slot: int = 0
var _active_ambience_pool: String = ""
var _active_ambience_path: String = ""
var _ambience_tween: Tween = null
var _last_variant_by_cue: Dictionary = {}
var _pools_ready: bool = false


func _init() -> void:
	name = "AudioCueRouter"
	_rng.seed = int(Time.get_ticks_usec()) ^ int(OS.get_process_id() * 1597334677)


func _ready() -> void:
	_ensure_pools()


## Configures the router from [param catalog] and the full `audio_config.json` dictionary.
func setup(catalog: AudioCatalog, cfg: Dictionary = {}) -> void:
	_catalog = catalog
	_cfg = cfg.duplicate(true) if not cfg.is_empty() else {}
	_ensure_pools()


## Seeds the private presentation-only RNG explicitly (for deterministic variant tests).
func set_rng_seed(seed_value: int) -> void:
	_rng.seed = seed_value


## Returns the pre-allocated SFX pool size.
func sfx_pool_size() -> int:
	return _sfx_pool.size()


## Returns the pre-allocated UI pool size.
func ui_pool_size() -> int:
	return _ui_pool.size()


## Returns the pre-allocated Ambience A/B player count (always `2` once ready).
func ambience_player_count() -> int:
	return _ambience_players.size()


## Returns the currently active ambience pool ID (or `""` if silent).
func active_ambience_pool() -> String:
	return _active_ambience_pool


## Computes the target ambience playback volume in decibels for [param pool_id] and optional
## [param file_path] by summing `ambience.volume_db`, optional `ambience.pools[pool_id].volume_db`,
## and optional `ambience.track_volumes_db` (matched by exact path, filename, or stem), clamped to
## `[AudioBusController.MIN_DB, 6.0]`.
func ambience_target_volume_db(pool_id: String, file_path: String = "") -> float:
	var amb_raw: Variant = _cfg.get("ambience", {})
	if not (amb_raw is Dictionary):
		return 0.0
	var amb_cfg: Dictionary = amb_raw as Dictionary
	var base_db: float = _safe_db(amb_cfg.get("volume_db", 0.0), 0.0)
	var pool_db: float = 0.0
	var pools_raw: Variant = amb_cfg.get("pools", {})
	if pools_raw is Dictionary and pool_id != "":
		var pool_cfg_raw: Variant = (pools_raw as Dictionary).get(pool_id, {})
		if pool_cfg_raw is Dictionary:
			pool_db = _safe_db((pool_cfg_raw as Dictionary).get("volume_db", 0.0), 0.0)
	var track_db: float = 0.0
	var tracks_raw: Variant = amb_cfg.get("track_volumes_db", {})
	var fp: String = file_path.strip_edges()
	if tracks_raw is Dictionary and fp != "":
		var tracks: Dictionary = tracks_raw as Dictionary
		if tracks.has(fp):
			track_db = _safe_db(tracks[fp], 0.0)
		else:
			var fname: String = fp.get_file()
			if fname != "" and tracks.has(fname):
				track_db = _safe_db(tracks[fname], 0.0)
			else:
				var stem: String = fname.get_basename()
				if stem != "" and tracks.has(stem):
					track_db = _safe_db(tracks[stem], 0.0)
	return clampf(base_db + pool_db + track_db, AudioBusController.MIN_DB, MAX_AMBIENCE_VOLUME_DB)


## Returns the target playback volume in decibels for the active ambience bed,
## or [constant AudioBusController.MIN_DB] when ambience is silent.
func active_ambience_volume_db() -> float:
	if _active_ambience_pool == "":
		return AudioBusController.MIN_DB
	return ambience_target_volume_db(_active_ambience_pool, _active_ambience_path)


## Returns the configured ambience bed crossfade rotation interval in seconds (`<= 0.0` disables rotation).
func ambience_rotate_sec() -> float:
	var amb_cfg: Variant = _cfg.get("ambience", {})
	if amb_cfg is Dictionary:
		return maxf(0.0, float((amb_cfg as Dictionary).get("rotate_sec", DEFAULT_AMBIENCE_ROTATE_SEC)))
	return DEFAULT_AMBIENCE_ROTATE_SEC


## Gently A/B crossfades to another looping bed within the currently active ambience pool.
## Returns `false` if no ambience pool is active or the pool has fewer than `2` files.
func rotate_ambience_now() -> bool:
	_ensure_pools()
	if _active_ambience_pool == "" or _catalog == null:
		return false
	var files: PackedStringArray = _catalog.ambience_files(_active_ambience_pool)
	if files.size() < 2:
		return false
	var next_path: String = _pick_variant("amb:" + _active_ambience_pool, files)
	var stream: AudioStream = _catalog.load_stream(next_path)
	if stream == null:
		return false
	_enable_ambience_loop(stream)
	_active_ambience_path = next_path
	_crossfade_to_ambience_stream(stream, ambience_target_volume_db(_active_ambience_pool, next_path))
	_arm_ambience_rotation(files.size())
	return true


## Plays a gameplay SFX cue from the pre-allocated `&"SFX"` pool. Returns `false` silently if missing.
func play_sfx(cue_id: String) -> bool:
	return _play_cue(true, cue_id)


## Plays a UI interaction cue from the pre-allocated `&"UI"` pool. Returns `false` silently if missing.
func play_ui(cue_id: String) -> bool:
	return _play_cue(false, cue_id)


func _play_cue(is_sfx: bool, cue_id: String) -> bool:
	if _catalog == null or cue_id == "":
		return false
	_ensure_pools()
	var files: PackedStringArray = _catalog.sfx_cue_files(cue_id) if is_sfx else _catalog.ui_cue_files(cue_id)
	if files.is_empty():
		return false
	var meta: Dictionary = _catalog.sfx_cue_meta(cue_id) if is_sfx else _catalog.ui_cue_meta(cue_id)
	return _play_from_pool(
		_sfx_pool if is_sfx else _ui_pool, is_sfx, ("sfx:" if is_sfx else "ui:") + cue_id, files, meta
	)


## Crossfades the A/B `&"Ambience"` players to [param pool_id] (or fades out if empty / no files),
## enabling seamless looping on the loaded stream and scheduling gentle multi-bed crossfade rotation.
func set_ambience(pool_id: String) -> bool:
	_ensure_pools()
	var target: String = pool_id.strip_edges()
	if target == _active_ambience_pool and target != "":
		return true
	if target == "" or _catalog == null:
		_active_ambience_pool = ""
		_active_ambience_path = ""
		_stop_ambience_rotation()
		_fade_out_all_ambience()
		return false
	var files: PackedStringArray = _catalog.ambience_files(target)
	if files.is_empty():
		_active_ambience_pool = ""
		_active_ambience_path = ""
		_stop_ambience_rotation()
		_fade_out_all_ambience()
		return false
	var picked_path: String = _pick_variant("amb:" + target, files)
	var stream: AudioStream = _catalog.load_stream(picked_path)
	if stream == null:
		return false
	_enable_ambience_loop(stream)
	_active_ambience_pool = target
	_active_ambience_path = picked_path
	_crossfade_to_ambience_stream(stream, ambience_target_volume_db(target, picked_path))
	_arm_ambience_rotation(files.size())
	return true


## Maps a pure-dict `ADR-0006` action name + result payload to canonical SFX cues and plays them.
## Returns the ordered list of resolved cue IDs (even when audio files are absent, for unit testing).
func on_action_result(action: String, res: Dictionary) -> Array[String]:
	var cues: Array[String] = resolve_action_cues(action, res)
	for cid in cues:
		play_sfx(cid)
	return cues


## Maps an array of pure-dict `ADR-0006` `result.events` entries to canonical SFX cues and plays them.
func on_session_events(events: Array) -> Array[String]:
	var cues: Array[String] = resolve_event_cues(events)
	for cid in cues:
		play_sfx(cid)
	return cues


const _OK_ACTION_CUES: Dictionary = {
	"end_season": "turn_settle",
	"advance_season": "turn_settle",
	"end_turn": "turn_settle",
	"refine": "craft_forge",
	"custom_forge": "craft_forge",
	"named_forge": "craft_forge",
	"tier_raise": "craft_forge",
	"commission_tier_raise": "craft_forge",
	"temper_affixes": "craft_forge",
	"elevate_grade": "craft_forge",
	"attune_natal": "craft_forge",
	"craft_pill": "craft_pill",
	"brew": "craft_pill",
	"brew_pill": "craft_pill",
	"alchemy": "craft_pill",
	"craft_talisman": "craft_talisman",
	"draw_talisman": "craft_talisman",
	"seal_phu_bao": "craft_talisman",
	"inscribe_talisman": "craft_talisman",
	"auction": "auction_bid",
	"auction_bid": "auction_bid",
	"tame": "beast_tame",
	"beast_tame": "beast_tame",
	"hatch": "beast_tame",
	"hatch_egg": "beast_tame",
	"advance_beast": "beast_tame",
	"evolve_swarm": "beast_tame",
}
const _SIMPLE_EVENT_CUES: Dictionary = {
	"tribulation_wave": "tribulation_wave",
	"tribulation_pass": "tribulation_pass",
	"tribulation_fail": "tribulation_fail",
	"combat_hit": "combat_hit",
	"combat_crit": "combat_crit",
	"refine": "craft_forge",
	"forge": "craft_forge",
	"craft_forge": "craft_forge",
	"craft_pill": "craft_pill",
	"alchemy": "craft_pill",
	"pill_brewed": "craft_pill",
	"craft_talisman": "craft_talisman",
	"talisman_drawn": "craft_talisman",
	"phu_bao_sealed": "craft_talisman",
	"auction_won": "auction_won",
	"tame": "beast_tame",
	"beast_tame": "beast_tame",
	"beast_tamed": "beast_tame",
	"achievement": "achievement_unlock",
	"achievement_unlock": "achievement_unlock",
	"event_open": "event_open",
	"pending_event": "event_open",
	"end_season": "turn_settle",
	"advance_season": "turn_settle",
	"turn_settle": "turn_settle",
}


## Pure deterministic cue resolver for an action name + pure-dict return payload.
static func resolve_action_cues(action: String, res: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	var ok: bool = bool(res.get("ok", false))
	var act: String = action.strip_edges().to_lower()
	var events_raw: Variant = res.get("events", [])
	if events_raw is Array:
		for ec in resolve_event_cues(events_raw as Array):
			_append_unique(out, seen, ec)
	if act == "breakthrough":
		if (
			not seen.has("breakthrough_success")
			and not seen.has("breakthrough_fail")
			and not seen.has("tribulation_start")
		):
			_append_unique(out, seen, "breakthrough_success" if ok else "breakthrough_fail")
	elif act in ["tribulation", "start_tribulation"]:
		_append_unique(out, seen, "tribulation_start")
	elif act in ["combat", "fight", "spar", "practice_fight"]:
		if not seen.has("combat_win") and not seen.has("combat_loss"):
			_append_unique(out, seen, "combat_start")
	elif ok and _OK_ACTION_CUES.has(act):
		_append_unique(out, seen, str(_OK_ACTION_CUES[act]))
	var newly_raw: Variant = res.get("newly_earned_achievements", [])
	if newly_raw is Array and not (newly_raw as Array).is_empty():
		_append_unique(out, seen, "achievement_unlock")
	return out


## Pure deterministic cue resolver for pure-dict `result.events` payloads.
static func resolve_event_cues(events: Array) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	for raw_ev in events:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		var kind: String = str(ev.get("kind", "")).strip_edges().to_lower()
		if _SIMPLE_EVENT_CUES.has(kind):
			_append_unique(out, seen, str(_SIMPLE_EVENT_CUES[kind]))
			continue
		match kind:
			"breakthrough":
				var passed: bool = bool(ev.get("success", ev.get("ok", ev.get("passed", true))))
				_append_unique(out, seen, "breakthrough_success" if passed else "breakthrough_fail")
			"tribulation":
				var phase: String = str(ev.get("phase", ev.get("status", ""))).to_lower()
				if phase == "wave":
					_append_unique(out, seen, "tribulation_wave")
				elif ev.has("survived") or phase in ["passed", "pass", "survived", "failed", "fail"]:
					var survived: bool = bool(ev.get("survived", phase in ["passed", "pass", "survived"]))
					_append_unique(out, seen, "tribulation_pass" if survived else "tribulation_fail")
				else:
					_append_unique(out, seen, "tribulation_start")
			"combat", "fight", "spar":
				var outcome: String = str(ev.get("outcome", ev.get("result", ""))).to_lower()
				if outcome in ["win", "won", "victory"] or (ev.has("won") and bool(ev.get("won", false))):
					_append_unique(out, seen, "combat_win")
				elif outcome in ["loss", "lost", "defeat"] or (ev.has("won") and not bool(ev.get("won", true))):
					_append_unique(out, seen, "combat_loss")
				elif bool(ev.get("crit", false)):
					_append_unique(out, seen, "combat_crit")
				elif bool(ev.get("hit", false)):
					_append_unique(out, seen, "combat_hit")
				else:
					_append_unique(out, seen, "combat_start")
			"auction", "auction_bid":
				_append_unique(
					out,
					seen,
					(
						"auction_won"
						if (bool(ev.get("won", false)) or str(ev.get("outcome", "")).to_lower() == "won")
						else "auction_bid"
					)
				)
	return out


static func _append_unique(out: Array[String], seen: Dictionary, cue_id: String) -> void:
	if cue_id != "" and not seen.has(cue_id):
		seen[cue_id] = true
		out.append(cue_id)


func _ensure_pools() -> void:
	if _pools_ready:
		return
	_spawn_pool(
		_sfx_pool,
		maxi(1, int((_cfg.get("sfx", {}) as Dictionary).get("pool_size", DEFAULT_SFX_POOL_SIZE))),
		"SfxPlayer_%d",
		&"SFX"
	)
	_spawn_pool(
		_ui_pool,
		maxi(1, int((_cfg.get("ui", {}) as Dictionary).get("pool_size", DEFAULT_UI_POOL_SIZE))),
		"UiPlayer_%d",
		&"UI"
	)
	_spawn_pool(_ambience_players, 2, "AmbiencePlayer_%d", &"Ambience", true)
	if _ambience_rotate_timer == null:
		_ambience_rotate_timer = Timer.new()
		_ambience_rotate_timer.name = "AmbienceRotateTimer"
		_ambience_rotate_timer.one_shot = true
		_ambience_rotate_timer.autostart = false
		_ambience_rotate_timer.timeout.connect(_on_ambience_rotate_timeout)
		add_child(_ambience_rotate_timer)
	_pools_ready = true


func _spawn_pool(
	target: Array[AudioStreamPlayer], count: int, name_fmt: String, bus_name: StringName, is_ambience: bool = false
) -> void:
	for i in count:
		var p := AudioStreamPlayer.new()
		p.name = name_fmt % i
		p.bus = bus_name
		if is_ambience:
			p.volume_db = AudioBusController.MIN_DB
			p.finished.connect(_on_ambience_finished.bind(i))
		add_child(p)
		target.append(p)


func _play_from_pool(
	pool: Array[AudioStreamPlayer], is_sfx: bool, cache_key: String, files: PackedStringArray, meta: Dictionary
) -> bool:
	if pool.is_empty() or files.is_empty():
		return false
	var chosen_path: String = _pick_variant(cache_key, files)
	var stream: AudioStream = _catalog.load_stream(chosen_path)
	if stream == null:
		return false
	var player: AudioStreamPlayer = _acquire_player(pool, is_sfx)
	if player == null:
		return false
	player.stream = stream
	player.volume_db = float(meta.get("volume_db", 0.0))
	var jitter: float = maxf(0.0, float(meta.get("pitch_jitter", 0.0)))
	player.pitch_scale = (1.0 + _rng.randf_range(-jitter, jitter)) if jitter > 0.0 else 1.0
	if is_inside_tree():
		player.play()
	return true


func _acquire_player(pool: Array[AudioStreamPlayer], is_sfx: bool) -> AudioStreamPlayer:
	for p in pool:
		if not p.playing:
			return p
	var idx: int = _sfx_cursor if is_sfx else _ui_cursor
	var chosen: AudioStreamPlayer = pool[idx % pool.size()]
	if is_sfx:
		_sfx_cursor = (idx + 1) % pool.size()
	else:
		_ui_cursor = (idx + 1) % pool.size()
	return chosen


func _pick_variant(cache_key: String, files: PackedStringArray) -> String:
	if files.size() == 1:
		return files[0]
	var last_idx: int = int(_last_variant_by_cue.get(cache_key, -1))
	var idx: int = _rng.randi_range(0, files.size() - 1)
	if idx == last_idx:
		idx = (idx + 1 + _rng.randi_range(0, files.size() - 2)) % files.size()
	_last_variant_by_cue[cache_key] = idx
	return files[idx]


func _fade_out_all_ambience() -> void:
	_kill_ambience_tween()
	var fade_sec: float = maxf(
		0.0, float((_cfg.get("ambience", {}) as Dictionary).get("fade_sec", DEFAULT_AMBIENCE_FADE_SEC))
	)
	if not is_inside_tree() or fade_sec <= 0.0:
		for p in _ambience_players:
			p.stop()
			p.volume_db = AudioBusController.MIN_DB
		return
	var any_playing: bool = false
	for p in _ambience_players:
		if p.playing:
			any_playing = true
			break
	if not any_playing:
		return
	_ambience_tween = create_tween()
	_ambience_tween.set_parallel(true)
	for p in _ambience_players:
		if p.playing:
			_ambience_tween.tween_property(p, "volume_db", AudioBusController.MIN_DB, fade_sec)
	_ambience_tween.chain().tween_callback(
		func():
			for p in _ambience_players:
				p.stop()
	)


func _kill_ambience_tween() -> void:
	if _ambience_tween != null and _ambience_tween.is_valid():
		_ambience_tween.kill()
	_ambience_tween = null


static func _safe_db(raw: Variant, fallback: float = 0.0) -> float:
	if raw == null or not (raw is int or raw is float):
		return fallback
	var val: float = float(raw)
	if is_nan(val) or is_inf(val):
		return fallback
	return val


static func _enable_ambience_loop(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD


func _crossfade_to_ambience_stream(stream: AudioStream, target_volume_db: float = 0.0) -> void:
	var old_slot: int = _ambience_active_slot
	var new_slot: int = 1 - old_slot
	_ambience_active_slot = new_slot
	var old_player: AudioStreamPlayer = _ambience_players[old_slot]
	var new_player: AudioStreamPlayer = _ambience_players[new_slot]
	new_player.stream = stream
	var target_db: float = clampf(
		_safe_db(target_volume_db, 0.0), AudioBusController.MIN_DB, MAX_AMBIENCE_VOLUME_DB
	)
	var fade_sec: float = maxf(
		0.0, float((_cfg.get("ambience", {}) as Dictionary).get("fade_sec", DEFAULT_AMBIENCE_FADE_SEC))
	)
	_kill_ambience_tween()
	if not is_inside_tree() or fade_sec <= 0.0:
		old_player.stop()
		old_player.volume_db = AudioBusController.MIN_DB
		new_player.volume_db = target_db
		if is_inside_tree():
			new_player.play()
		return
	new_player.volume_db = AudioBusController.MIN_DB
	new_player.play()
	_ambience_tween = create_tween()
	_ambience_tween.set_parallel(true)
	_ambience_tween.tween_property(new_player, "volume_db", target_db, fade_sec)
	if old_player.playing:
		_ambience_tween.tween_property(old_player, "volume_db", AudioBusController.MIN_DB, fade_sec)
		_ambience_tween.chain().tween_callback(old_player.stop)


func _arm_ambience_rotation(file_count: int) -> void:
	_stop_ambience_rotation()
	if _ambience_rotate_timer == null or not is_inside_tree():
		return
	var rot_sec: float = ambience_rotate_sec()
	if file_count < 2 or rot_sec <= 0.0:
		return
	_ambience_rotate_timer.start(rot_sec)


func _stop_ambience_rotation() -> void:
	if _ambience_rotate_timer != null and not _ambience_rotate_timer.is_stopped():
		_ambience_rotate_timer.stop()


func _on_ambience_rotate_timeout() -> void:
	rotate_ambience_now()


func _on_ambience_finished(slot: int) -> void:
	if slot != _ambience_active_slot or _active_ambience_pool == "" or _catalog == null:
		return
	var files: PackedStringArray = _catalog.ambience_files(_active_ambience_pool)
	if files.is_empty():
		return
	var next_path: String = _pick_variant("amb:" + _active_ambience_pool, files)
	var stream: AudioStream = _catalog.load_stream(next_path)
	if stream == null:
		return
	_enable_ambience_loop(stream)
	_active_ambience_path = next_path
	var player: AudioStreamPlayer = _ambience_players[slot]
	player.stream = stream
	player.volume_db = ambience_target_volume_db(_active_ambience_pool, next_path)
	if is_inside_tree():
		player.play()
