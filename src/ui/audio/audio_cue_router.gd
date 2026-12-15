class_name AudioCueRouter
extends Node
## Pure Presentation SFX, UI, and Ambience cue router (System #38 Audio, ADR-0006).
## Pre-allocates fixed `AudioStreamPlayer` pools (`8` SFX, `4` UI, `2` Ambience A/B crossfade)
## with strictly zero runtime node spawning, zero `_process()` polling, and zero simulation coupling.
## Silently no-ops with zero errors when a cue has no dropped-in audio files yet.

## Emitted when a gameplay SFX cue is played via [method play_sfx].
signal sfx_cue_played(cue_id: String)
## Emitted when a UI feedback cue is played via [method play_ui].
signal ui_cue_played(cue_id: String)

const DEFAULT_SFX_POOL_SIZE: int = 8
const DEFAULT_UI_POOL_SIZE: int = 4
const DEFAULT_AMBIENCE_FADE_SEC: float = 2.5
const DEFAULT_AMBIENCE_ROTATE_SEC: float = 120.0
const MAX_AMBIENCE_VOLUME_DB: float = 6.0
const MIN_AMBIENCE_DUCK_DB: float = -24.0
const UI_AUDIO_SILENT_META: StringName = &"ui_audio_silent"
const UI_AUDIO_CUE_META: StringName = &"ui_audio_cue"
const _UI_AUDIO_BOUND_META: StringName = &"_audio_cue_router_ui_bound"
const DEFAULT_BUTTON_COOLDOWN_MS: int = 35
const DEFAULT_SLIDER_COOLDOWN_MS: int = 60
## Rolling rate limit for Observer clock speed switches (`>= 60 ms` minimum gap so rapid key-repeat never stacks).
const DEFAULT_OBSERVER_SPEED_COOLDOWN_MS: int = 60
## Rolling rate limit for Observer auto-pause chimes (`>= 500 ms` minimum gap, `<= 2 chimes/s` per observer UX spec).
const DEFAULT_OBSERVER_AUTO_PAUSE_COOLDOWN_MS: int = 500
## Rolling rate limit for God-Mode divine commit bronze temple bell (`>= 500 ms` minimum gap so rapid commits never clip).
const DEFAULT_DIVINE_BELL_COOLDOWN_MS: int = 500
## Bounded LRU cap for cached SFX/UI/Ambience AudioStreams so 20-hour runs never accumulate unbounded RAM (FP-66).
const MAX_SFX_STREAM_CACHE: int = 64

## Configurable upper bound on cached SFX/UI/Ambience streams tracked in the catalog cache (clamped `>= 4`).
var max_sfx_stream_cache: int = MAX_SFX_STREAM_CACHE

var _catalog: AudioCatalog = null
var _cfg: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _sfx_stream_lru: Array[String] = []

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
var _ambience_duck_tween: Tween = null
var _ambience_duck_db: float = 0.0
var _last_variant_by_cue: Dictionary = {}
var _last_played_pitch_scale: float = 1.0
var _pools_ready: bool = false

var _bound_ui_root: Node = null
var _bound_tree: SceneTree = null
var _bound_ui_entries: Dictionary = {}  # node_id: int -> Array[Dictionary] ({sig: StringName, cb: Callable})
var _dragging_sliders: Dictionary = {}  # instance_id -> true
var _spin_interacted_ms: Dictionary = {}  # instance_id -> int ticks_msec
var _holding_spinboxes: Dictionary = {}  # instance_id -> true (mouse button held on SpinBox arrow for auto-repeat)
var _last_button_ms: int = -1000
var _last_tab_ms: int = -1000
var _last_slider_ms: int = -1000
var _last_observer_speed_ms: int = -10000
var _last_observer_auto_pause_ms: int = -10000
var _last_divine_bell_ms: int = -10000


func _init() -> void:
	name = "AudioCueRouter"
	_rng.seed = int(Time.get_ticks_usec()) ^ int(OS.get_process_id() * 1597334677)


func _ready() -> void:
	_ensure_pools()


func _exit_tree() -> void:
	unbind_ui_tree()
	_kill_ambience_tween()
	_stop_ambience_rotation()
	for p in _ambience_players:
		if p != null and is_instance_valid(p):
			p.stop()
	for p in _sfx_pool:
		if p != null and is_instance_valid(p):
			p.stop()
	for p in _ui_pool:
		if p != null and is_instance_valid(p):
			p.stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		unbind_ui_tree()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_holding_spinboxes.clear()


## Configures the router from [param catalog] and the full `audio_config.json` dictionary.
func setup(catalog: AudioCatalog, cfg: Dictionary = {}) -> void:
	if _catalog != catalog:
		_sfx_stream_lru.clear()
	_catalog = catalog
	_cfg = cfg.duplicate(true) if not cfg.is_empty() else {}
	_ensure_pools()


## Returns the current number of SFX/UI/Ambience streams tracked by the bounded LRU cache (FP-66).
func sfx_stream_cache_size() -> int:
	return _sfx_stream_lru.size()


## Returns the LRU-ordered list of cached SFX/UI/Ambience stream paths (oldest first, FP-66).
func cached_sfx_paths() -> Array[String]:
	return _sfx_stream_lru.duplicate()


func _load_cached_stream(res_path: String) -> AudioStream:
	if _catalog == null or res_path == "":
		return null
	var stream: AudioStream = _catalog.load_stream(res_path)
	if stream == null:
		return null
	var existing_idx: int = _sfx_stream_lru.find(res_path)
	if existing_idx >= 0:
		_sfx_stream_lru.remove_at(existing_idx)
	_sfx_stream_lru.append(res_path)
	var cap: int = maxi(4, max_sfx_stream_cache)
	while _sfx_stream_lru.size() > cap:
		var evict_idx: int = -1
		for i in _sfx_stream_lru.size():
			var cand: String = _sfx_stream_lru[i]
			if cand != _active_ambience_path:
				evict_idx = i
				break
		if evict_idx < 0:
			break
		var evict_path: String = _sfx_stream_lru[evict_idx]
		_sfx_stream_lru.remove_at(evict_idx)
		if "_stream_cache" in _catalog:
			var sc: Variant = _catalog.get("_stream_cache")
			if sc is Dictionary:
				(sc as Dictionary).erase(evict_path)
	return stream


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
	var stream: AudioStream = _load_cached_stream(next_path)
	if stream == null:
		return false
	_enable_ambience_loop(stream)
	_active_ambience_path = next_path
	_crossfade_to_ambience_stream(stream, effective_ambience_volume_db())
	_arm_ambience_rotation(files.size())
	return true


## Returns the current ambience ducking offset in decibels (`<= 0.0`, e.g. `-6.0` during fights).
func current_ambience_duck_db() -> float:
	return _ambience_duck_db


## Returns the effective active ambience volume in decibels including [method current_ambience_duck_db],
## or [constant AudioBusController.MIN_DB] when ambience is silent.
func effective_ambience_volume_db() -> float:
	if _active_ambience_pool == "":
		return AudioBusController.MIN_DB
	return clampf(
		active_ambience_volume_db() + _ambience_duck_db, AudioBusController.MIN_DB, MAX_AMBIENCE_VOLUME_DB
	)


## Smoothly attenuates or restores the active ambience bed by [param duck_db] (clamped to `[-24.0, 0.0]`)
## over [param fade_sec] seconds (e.g. `-6.0 dB` during active `FightScreen` combat).
func set_ambience_duck_db(duck_db: float, fade_sec: float = 0.35) -> void:
	_ensure_pools()
	var target_duck: float = clampf(_safe_db(duck_db, 0.0), MIN_AMBIENCE_DUCK_DB, 0.0)
	if is_equal_approx(_ambience_duck_db, target_duck):
		return
	_ambience_duck_db = target_duck
	if _active_ambience_pool == "" or _ambience_players.is_empty():
		return
	var active_p: AudioStreamPlayer = _ambience_players[_ambience_active_slot]
	var target_db: float = effective_ambience_volume_db()
	if _ambience_tween != null and _ambience_tween.is_valid():
		_ambience_tween.kill()
		_ambience_tween = null
		var inactive_slot: int = 1 - _ambience_active_slot
		if inactive_slot >= 0 and inactive_slot < _ambience_players.size():
			var inactive_p: AudioStreamPlayer = _ambience_players[inactive_slot]
			inactive_p.stop()
			inactive_p.volume_db = AudioBusController.MIN_DB
	_kill_ambience_duck_tween()
	var dur: float = maxf(0.0, fade_sec)
	if not is_inside_tree() or dur <= 0.0:
		active_p.volume_db = target_db
		return
	_ambience_duck_tween = create_tween()
	_ambience_duck_tween.tween_property(active_p, "volume_db", target_db, dur)


## Returns the pitch scale applied to the most recently played SFX or UI cue (for diagnostics/tests).
func last_played_pitch_scale() -> float:
	return _last_played_pitch_scale


## Recursively binds [BaseButton], [TabBar]/[TabContainer], [Slider], and [SpinBox] controls under
## [param root] (and dynamically added descendants via `SceneTree.node_added`) to play `button_click`,
## `tab_switch`, and throttled `slider_tick` UI cues. Deduplicated per control and opt-out via
## `&"ui_audio_silent"`, or custom cue override via `&"ui_audio_cue"`.
func bind_ui_tree(root: Node) -> void:
	unbind_ui_tree()
	if root == null or not is_instance_valid(root):
		return
	_bound_ui_root = root
	_attach_ui_subtree(root)
	if root.is_inside_tree():
		_bound_tree = root.get_tree()
		if _bound_tree != null and not _bound_tree.node_added.is_connected(_on_tree_node_added):
			_bound_tree.node_added.connect(_on_tree_node_added)


## Disconnects the global UI control binder cleanly (safe to call repeatedly; called on `_exit_tree`).
func unbind_ui_tree() -> void:
	if _bound_tree != null and is_instance_valid(_bound_tree):
		if _bound_tree.node_added.is_connected(_on_tree_node_added):
			_bound_tree.node_added.disconnect(_on_tree_node_added)
	for raw_nid in _bound_ui_entries:
		var obj: Object = instance_from_id(int(raw_nid))
		if obj != null and is_instance_valid(obj):
			var conns_raw: Variant = _bound_ui_entries[raw_nid]
			if conns_raw is Array:
				for entry in conns_raw as Array:
					if not (entry is Dictionary):
						continue
					var sig_name: StringName = (entry as Dictionary).get("sig", &"") as StringName
					var cb: Callable = (entry as Dictionary).get("cb", Callable()) as Callable
					if sig_name != &"" and cb.is_valid() and obj.is_connected(sig_name, cb):
						obj.disconnect(sig_name, cb)
			if obj.has_meta(_UI_AUDIO_BOUND_META):
				obj.remove_meta(_UI_AUDIO_BOUND_META)
	_bound_ui_entries.clear()
	_bound_tree = null
	_bound_ui_root = null
	_dragging_sliders.clear()
	_spin_interacted_ms.clear()
	_holding_spinboxes.clear()


## Plays a gameplay SFX cue from the pre-allocated `&"SFX"` pool. Returns `false` silently if missing.
func play_sfx(cue_id: String, pitch_mult: float = 1.0, volume_offset_db: float = 0.0) -> bool:
	return _play_cue(true, cue_id, pitch_mult, volume_offset_db)


## Plays a UI interaction cue from the pre-allocated `&"UI"` pool. Returns `false` silently if missing.
func play_ui(cue_id: String, pitch_mult: float = 1.0, volume_offset_db: float = 0.0) -> bool:
	return _play_cue(false, cue_id, pitch_mult, volume_offset_db)


func _play_cue(is_sfx: bool, cue_id: String, pitch_mult: float = 1.0, volume_offset_db: float = 0.0) -> bool:
	if _catalog == null or cue_id == "":
		return false
	_ensure_pools()
	var files: PackedStringArray = _catalog.sfx_cue_files(cue_id) if is_sfx else _catalog.ui_cue_files(cue_id)
	if files.is_empty():
		return false
	var meta: Dictionary = _catalog.sfx_cue_meta(cue_id) if is_sfx else _catalog.ui_cue_meta(cue_id)
	var played: bool = _play_from_pool(
		_sfx_pool if is_sfx else _ui_pool,
		is_sfx,
		("sfx:" if is_sfx else "ui:") + cue_id,
		files,
		meta,
		pitch_mult,
		volume_offset_db
	)
	if played:
		if is_sfx:
			sfx_cue_played.emit(cue_id)
		else:
			ui_cue_played.emit(cue_id)
	return played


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
	var stream: AudioStream = _load_cached_stream(picked_path)
	if stream == null:
		return false
	_enable_ambience_loop(stream)
	_active_ambience_pool = target
	_active_ambience_path = picked_path
	_crossfade_to_ambience_stream(stream, effective_ambience_volume_db())
	_arm_ambience_rotation(files.size())
	return true


const _UI_CUE_IDS: Dictionary = {
	"alert_warn": true,
	"button_click": true,
	"refusal": true,
	"save_ok": true,
	"slider_tick": true,
	"tab_switch": true,
	"toast_notify": true,
	"window_close": true,
	"window_open": true,
}

const _ACTION_STYLE_OVERRIDES: Dictionary = {
	"equip": {"pitch": 1.15, "vol_db": -2.5},
	"unequip": {"pitch": 0.86, "vol_db": -3.5},
	"learn": {"pitch": 1.04, "vol_db": -2.0},
	"learn_blueprint": {"pitch": 1.06, "vol_db": -2.5},
	"learn_sect_diagram": {"pitch": 1.02, "vol_db": -1.5},
	"learn_sect_cong_phap": {"pitch": 1.00, "vol_db": -1.0},
	"formation_build": {"pitch": 0.96, "vol_db": -2.0},
	"buy_bulk": {"pitch": 1.03, "vol_db": 0.0},
	"sell_bulk": {"pitch": 0.97, "vol_db": 0.0},
	"pawn_item": {"pitch": 0.95, "vol_db": -0.5},
	"fence_shadow_item": {"pitch": 0.92, "vol_db": -1.0},
	"buy_shadow_lot": {"pitch": 0.96, "vol_db": 0.0},
	"abode_sleep": {"pitch": 0.94, "vol_db": -2.0},
	"toggle_great_project_access": {"pitch": 1.06, "vol_db": -3.5},
	"place_diagram_art": {"pitch": 1.12, "vol_db": -4.0},
	"place_diagram_preset_art": {"pitch": 1.12, "vol_db": -4.0},
	"set_diagram": {"pitch": 1.05, "vol_db": -3.0},
	"set_diagram_lay": {"pitch": 1.02, "vol_db": -3.0},
	"set_diagram_preset": {"pitch": 1.08, "vol_db": -3.5},
	"set_diagram_preset_lay": {"pitch": 1.02, "vol_db": -3.5},
	"set_slot": {"pitch": 1.15, "vol_db": -4.0},
	"set_talisman_guard": {"pitch": 1.08, "vol_db": -3.5},
	"set_art_guard": {"pitch": 1.08, "vol_db": -3.5},
	"reorder_plain_art": {"pitch": 1.14, "vol_db": -4.5},
	"set_fight_prep_talisman": {"pitch": 1.10, "vol_db": -3.5},
	"set_fight_prep_choice": {"pitch": 1.06, "vol_db": -2.5},
	"set_prep_choice_preset": {"pitch": 1.10, "vol_db": -2.5},
	"apply_advisor_prep_preset": {"pitch": 1.12, "vol_db": -3.0},
	"set_combat_belt_pill": {"pitch": 1.14, "vol_db": -4.5},
	"set_phu_bao_blind_auto_arm": {"pitch": 1.10, "vol_db": -4.0},
	"set_phu_bao_safety_latch": {"pitch": 1.08, "vol_db": -1.0},
	"set_retreat_wake_prefs": {"pitch": 1.04, "vol_db": -1.5},
	"set_si_chosen_tag": {"pitch": 1.05, "vol_db": -3.0},
	"toggle_utility_talisman": {"pitch": 1.10, "vol_db": -4.0},
	"toggle_beast_active": {"pitch": 1.06, "vol_db": -4.0},
	"set_beast_active": {"pitch": 1.06, "vol_db": -4.0},
	"bind_natal_beast": {"pitch": 1.06, "vol_db": 0.5},
	"unbind_natal_beast": {"pitch": 0.94, "vol_db": -2.5},
	"tend_beast": {"pitch": 1.12, "vol_db": -3.5},
	"release_beast": {"pitch": 0.92, "vol_db": -3.0},
	"cull_colony": {"pitch": 0.92, "vol_db": -4.0},
	"disband_colony": {"pitch": 0.90, "vol_db": -3.5},
	"set_colony_deploy": {"pitch": 1.08, "vol_db": -4.0},
	"set_colony_mode": {"pitch": 1.02, "vol_db": -4.5},
	"set_colony_breed_target": {"pitch": 1.10, "vol_db": -4.5},
	"set_colony_stone_substitute": {"pitch": 1.04, "vol_db": -4.0},
	"reorder_colony": {"pitch": 1.14, "vol_db": -5.0},
	"rename_beast": {"pitch": 1.10, "vol_db": -4.5},
	"travel_place": {"pitch": 1.08, "vol_db": -3.0},
	"person_travel": {"pitch": 1.08, "vol_db": -3.0},
	"teleport": {"pitch": 1.18, "vol_db": -2.0},
	"blink": {"pitch": 1.20, "vol_db": -2.5},
	"search": {"pitch": 1.06, "vol_db": -3.5},
	"cancel_sealing_job": {"pitch": 0.92, "vol_db": -4.0},
	"multi_end": {"pitch": 0.92, "vol_db": -3.5},
	"cancel_auction_consignment": {"pitch": 0.90, "vol_db": -3.5},
	"auction_enter": {"pitch": 1.02, "vol_db": -2.0},
	"watch_auction": {"pitch": 1.16, "vol_db": -5.0},
	"appraise_barter": {"pitch": 1.12, "vol_db": -4.0},
	"choose": {"pitch": 1.04, "vol_db": -4.0},
	"claim_sect_head_succession": {"pitch": 1.05, "vol_db": 1.0},
	"enter_evergreen_tournament": {"pitch": 1.04, "vol_db": -0.5},
	"use_sect_lever_dial": {"pitch": 1.06, "vol_db": -3.5},
	"use_sect_lever_vassal": {"pitch": 0.96, "vol_db": -2.0},
	"use_sect_lever_petition_thien_xu": {"pitch": 1.02, "vol_db": -1.5},
	"atone_sect_expulsion": {"pitch": 0.98, "vol_db": -1.5},
	"unallocate_mastery": {"pitch": 1.04, "vol_db": -1.5},
	"unallocate_way_node": {"pitch": 1.02, "vol_db": -1.5},
	"way_reroll_glimpse": {"pitch": 1.12, "vol_db": -3.0},
	"corroborate_discovery_clue": {"pitch": 1.08, "vol_db": -1.5},
	"discard_discovery_clue": {"pitch": 0.90, "vol_db": -4.5},
	"nurture": {"pitch": 1.12, "vol_db": -3.0},
	"discard_bound_artifact": {"pitch": 0.90, "vol_db": -3.5},
	"reattune_masterwork_art": {"pitch": 1.10, "vol_db": -1.5},
	"open_abode": {"pitch": 1.02, "vol_db": -1.0},
	"take_residence": {"pitch": 1.04, "vol_db": -2.0},
	"commission_own_great_project": {"pitch": 1.06, "vol_db": 0.5},
	"start_great_project_work": {"pitch": 1.08, "vol_db": -1.0},
	"set_wonder_priority": {"pitch": 1.08, "vol_db": -3.0},
	"quest_decline": {"pitch": 0.96, "vol_db": -1.5},
	"quest_abandon": {"pitch": 0.92, "vol_db": -4.0},
	"quest_drop": {"pitch": 0.92, "vol_db": -4.0},
	"quest_mission": {"pitch": 1.04, "vol_db": -1.5},
	"quest_start_stage": {"pitch": 1.08, "vol_db": -1.0},
	"quest_ask_work": {"pitch": 1.02, "vol_db": -2.5},
	"retire_peacefully": {"pitch": 0.94, "vol_db": -1.5},
	"end_playthrough": {"pitch": 0.88, "vol_db": -2.0},
	"meditate_heart_demon": {"pitch": 0.95, "vol_db": -2.0},
	"co_reside_dao_lu": {"pitch": 1.04, "vol_db": -1.0},
	"call_sworn_sibling_help": {"pitch": 1.06, "vol_db": -1.0},
	"dispatch_disciple_errand": {"pitch": 1.06, "vol_db": -2.0},
	"scavenge_ruin": {"pitch": 1.02, "vol_db": -2.5},
	"feed_beast_core": {"pitch": 1.10, "vol_db": -2.0},
	"pin_sovereign_priority": {"pitch": 1.08, "vol_db": -2.5},
	"use_sovereign_treasury_copay": {"pitch": 1.02, "vol_db": -0.5},
	"auction_jump_bid": {"pitch": 1.08, "vol_db": 0.5},
	"auction_proxy_bid": {"pitch": 1.04, "vol_db": -1.0},
	"glimpse_dao_way": {"pitch": 1.04, "vol_db": -1.5},
	"reroll_dao_way": {"pitch": 1.12, "vol_db": -3.0},
	"track_set_rumor": {"pitch": 1.10, "vol_db": -2.0},
	"harvest_and_replant": {"pitch": 1.05, "vol_db": 0.0},
	"enter_observer_mode": {"pitch": 1.00, "vol_db": -1.5},
	"enable_sandbox_mode": {"pitch": 1.04, "vol_db": -0.5},
	"detach_to_observer": {"pitch": 0.96, "vol_db": -2.0},
	"finalize_sandbox_death": {"pitch": 0.92, "vol_db": -1.5},
	"observer_set_watch": {"pitch": 1.08, "vol_db": -3.0},
	"observer_pin_replay": {"pitch": 1.06, "vol_db": -2.0},
	"observer_refresh_ratings": {"pitch": 1.04, "vol_db": -3.5},
}

const _REFINING_ACTIONS: Dictionary = {
	"refine": true,
	"custom_forge": true,
	"named_forge": true,
	"tier_raise": true,
	"commission_tier_raise": true,
	"temper_affixes": true,
	"elevate_grade": true,
	"attune_natal": true,
	"reattune_masterwork_art": true,
}

const _ALCHEMY_ACTIONS: Dictionary = {
	"craft": true,
	"craft_pill": true,
	"brew": true,
	"brew_pill": true,
	"alchemy": true,
}

const _SEALING_STEP_ACTIONS: Dictionary = {
	"seal_phu_bao": true,
	"multi_begin": true,
	"multi_step": true,
	"multi_continue": true,
}

const _REFINING_FAIL_OUTCOMES: Dictionary = {
	"cracked_billet": true,
	"safe_fail": true,
	"fail": true,
	"failed": true,
	"ruined": true,
}

const _ALCHEMY_FAIL_OUTCOMES: Dictionary = {
	"fail": true,
	"failed": true,
	"ruined": true,
	"dud": true,
	"charred": true,
}

const _WINTER_WORD_TOKENS: Dictionary = {
	"snow": true,
	"snowy": true,
	"glacier": true,
	"tundra": true,
	"frost": true,
	"frozen": true,
	"ice": true,
	"icy": true,
	"alpine": true,
	"băng": true,
	"tuyết": true,
	"hàn": true,
}

const _WINTER_PHRASE_PAIRS: Array = [
	["bắc", "cực"],
	["northern", "peaks"],
	["frost", "peak"],
]

const _TOKEN_SEPARATORS: String = " \t\n\r_-/.,;:()[]{}'\"!?·—–|"


static func _tokenize_lower(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var lower: String = text.to_lower()
	var cur: String = ""
	for i in lower.length():
		var ch: String = lower.substr(i, 1)
		if _TOKEN_SEPARATORS.find(ch) >= 0:
			if cur != "":
				out.append(cur)
				cur = ""
		else:
			cur += ch
	if cur != "":
		out.append(cur)
	return out


## Pure deterministic contextual ambience pool resolver (MP-37 / SJ-11 / FP-46, ADR-0006).
## Priority: silent (`on_title_screen`) > `tribulation_storm` > `abode_sanctum` (Abode / Refining / Talismans) >
## `market_auction` (Market / Barter / Auction) > `winter_peaks` > `map_default`.
## Location-driven: never keys on player membership `sect_key`, and uses exact word/token boundaries
## so substrings like `"hàn"` inside `"Thành"` or `"ice"` inside `"Justice"` never false-trigger.
static func resolve_ambience_pool(ctx: Dictionary) -> String:
	if bool(ctx.get("on_title_screen", false)) or bool(ctx.get("silent_ambience", false)):
		return ""
	if bool(ctx.get("in_tribulation", false)):
		return "tribulation_storm"
	if bool(ctx.get("in_abode", false)) or bool(ctx.get("in_workshop", false)):
		return "abode_sanctum"
	if (
		bool(ctx.get("in_market_auction", false))
		or bool(ctx.get("in_market", false))
		or bool(ctx.get("in_barter", false))
		or bool(ctx.get("in_auction", false))
	):
		return "market_auction"
	if bool(ctx.get("is_winter_peaks", false)):
		return "winter_peaks"
	if int(ctx.get("season", -1)) == 3:
		return "winter_peaks"
	var art_ctx: Dictionary = ctx.get("art_context", {}) as Dictionary if (ctx.get("art_context", null) is Dictionary) else {}
	var climate_band: String = str(ctx.get("climate_band", art_ctx.get("climate_band", ""))).strip_edges().to_lower()
	if climate_band == "cold":
		return "winter_peaks"
	if ctx.has("temp_c") and float(ctx.get("temp_c", 99.0)) <= 2.0:
		return "winter_peaks"
	var biome_str: String = str(ctx.get("biome", art_ctx.get("biome", "")))
	var hay: String = (
		"%s %s %s"
		% [
			biome_str,
			str(ctx.get("region_name", "")),
			str(ctx.get("place_name", "")),
		]
	)
	var tokens: PackedStringArray = _tokenize_lower(hay)
	for i in tokens.size():
		var tok: String = tokens[i]
		if _WINTER_WORD_TOKENS.has(tok):
			return "winter_peaks"
		if i + 1 < tokens.size():
			var next_tok: String = tokens[i + 1]
			for pair in _WINTER_PHRASE_PAIRS:
				var pa: Array = pair as Array
				if tok == str(pa[0]) and next_tok == str(pa[1]):
					return "winter_peaks"
	return "map_default"


static func _daodo_tier_rank(raw_kind: String) -> int:
	var k: String = raw_kind.strip_edges().to_lower()
	if k in ["keystone", "major_keystone", "start"]:
		return 3
	if k in ["notable", "mastery", "major", "cap", "capability"]:
		return 2
	return 1


static func _resolve_daodo_cue(res: Dictionary) -> String:
	var best: int = 1
	if bool(res.get("is_keystone", false)):
		best = maxi(best, 3)
	if bool(res.get("is_notable", false)):
		best = maxi(best, 2)
	var single_kind: String = str(res.get("node_kind", res.get("kind", "")))
	if single_kind != "":
		best = maxi(best, _daodo_tier_rank(single_kind))
	var kinds_raw: Variant = res.get("node_kinds", [])
	if kinds_raw is Array:
		for rk in kinds_raw as Array:
			best = maxi(best, _daodo_tier_rank(str(rk)))
	if best >= 3:
		return "sfx_daodo_keystone_awaken"
	if best == 2:
		return "sfx_daodo_notable_unlock"
	return "sfx_daodo_mark_allocate"


## Plays the seclusion wake-pause alert UI cue (`alert_warn`) when a retreat halts early.
func play_seclusion_pause() -> bool:
	return play_ui("alert_warn")


## Plays the seclusion completion settle SFX cue (`turn_settle`) when a multi-season retreat finishes cleanly.
func play_seclusion_complete() -> bool:
	return play_sfx("turn_settle", 1.02, -0.5)


## Plays the minor-stage advancement celebratory chime (`sfx_daodo_notable_unlock`, `-2.0 dB`).
func play_minor_stage_up() -> bool:
	return play_sfx("sfx_daodo_notable_unlock", 1.04, -2.0)


func _is_bus_audible(bus_name: StringName) -> bool:
	if _catalog == null:
		return false
	var master_idx: int = AudioServer.get_bus_index(&"Master")
	if master_idx >= 0 and AudioServer.is_bus_mute(master_idx):
		return false
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx >= 0 and AudioServer.is_bus_mute(bus_idx):
		return false
	return true


## Plays a crisp, rate-limited wood-block click when switching Observer clock speed (`pause`, `step`,
## `1x`, `4x`, `10x`, `run_until`). Safe no-op when headless/unconfigured or when Master/UI bus is muted.
func play_observer_speed_switch(speed_id: String, now_ms_override: int = -1) -> bool:
	if not _is_bus_audible(&"UI"):
		return false
	var now_ms: int = now_ms_override if now_ms_override >= 0 else Time.get_ticks_msec()
	if now_ms - _last_observer_speed_ms < DEFAULT_OBSERVER_SPEED_COOLDOWN_MS:
		return false
	var key: String = speed_id.strip_edges().to_lower()
	var pitch: float = 1.0
	var vol_db: float = -1.0
	match key:
		"pause", "paused", "0", "0x":
			pitch = 0.88
			vol_db = -1.5
		"step", "+1", "step_1":
			pitch = 0.96
			vol_db = -1.0
		"1x", "1", "normal":
			pitch = 1.00
			vol_db = -1.0
		"4x", "4", "fast":
			pitch = 1.10
			vol_db = -0.5
		"10x", "10", "very_fast", "run_until":
			pitch = 1.20
			vol_db = -0.5
		_:
			pitch = 1.00
			vol_db = -1.0
	var cue_id: String = "observer_speed_click"
	if _catalog.ui_cue_files(cue_id).is_empty():
		cue_id = "slider_tick"
	if _catalog.ui_cue_files(cue_id).is_empty():
		cue_id = "button_click"
	var played: bool = play_ui(cue_id, pitch, vol_db)
	if played:
		_last_observer_speed_ms = now_ms
	return played


## Plays a soft resonant guqin chime when an Observer auto-pause triggers, rate-limited to `>= 500 ms`
## (`<= 2 chimes/s`) so rapid steps never stack. Safe no-op when headless/unconfigured or muted.
func play_observer_auto_pause(priority: int = 1, now_ms_override: int = -1) -> bool:
	if not _is_bus_audible(&"SFX"):
		return false
	var now_ms: int = now_ms_override if now_ms_override >= 0 else Time.get_ticks_msec()
	if now_ms - _last_observer_auto_pause_ms < DEFAULT_OBSERVER_AUTO_PAUSE_COOLDOWN_MS:
		return false
	var prio: int = clampi(priority, 0, 3)
	var pitch: float = 0.96 + 0.05 * float(prio)
	var vol_db: float = -6.0 + 1.5 * float(prio)
	var cue_id: String = "observer_auto_pause"
	if _catalog.sfx_cue_files(cue_id).is_empty():
		cue_id = "sfx_way_unlock_guqin"
	var played: bool = false
	if not _catalog.sfx_cue_files(cue_id).is_empty():
		played = play_sfx(cue_id, pitch, vol_db)
	elif _is_bus_audible(&"UI"):
		played = play_ui("toast_notify", pitch, vol_db)
	if played:
		_last_observer_auto_pause_ms = now_ms
	return played


## Plays a resonant bronze temple bell cue on God-Mode (`Thiên Đạo`) commits, rate-limited to `>= 500 ms`
## so rapid commits never clip or spam audio. Gracefully no-ops when headless/unconfigured or muted.
func play_divine_bell(now_ms_override: int = -1) -> bool:
	if not _is_bus_audible(&"SFX"):
		return false
	var now_ms: int = now_ms_override if now_ms_override >= 0 else Time.get_ticks_msec()
	if now_ms - _last_divine_bell_ms < DEFAULT_DIVINE_BELL_COOLDOWN_MS:
		return false
	var cue_id: String = ""
	var pitch: float = 1.0
	var vol_db: float = -1.0
	if not _catalog.sfx_cue_files("divine_commit").is_empty():
		cue_id = "divine_commit"
	elif not _catalog.sfx_cue_files("sfx_divine_bell").is_empty():
		cue_id = "sfx_divine_bell"
	elif not _catalog.sfx_cue_files("sfx_sect_rank_bell").is_empty():
		cue_id = "sfx_sect_rank_bell"
		pitch = 0.88
		vol_db = -1.5
	elif not _catalog.sfx_cue_files("sfx_daodo_keystone_awaken").is_empty():
		cue_id = "sfx_daodo_keystone_awaken"
		pitch = 0.90
		vol_db = -2.0
	if cue_id == "":
		return false
	var played: bool = play_sfx(cue_id, pitch, vol_db)
	if played:
		_last_divine_bell_ms = now_ms
	return played


## Resets Observer audio cooldown timestamps (for clean scene switches or deterministic tests).
func reset_observer_audio_cooldowns() -> void:
	_last_observer_speed_ms = -10000
	_last_observer_auto_pause_ms = -10000
	_last_divine_bell_ms = -10000


## Resolves subtle ascending pitch modulation (`0.96 -> 1.12`) across multi-season `seal_phu_bao` steps.
static func resolve_seal_step_pitch(res: Dictionary) -> float:
	var planned: int = int(res.get("planned_seasons", res.get("total_steps", 0)))
	var elapsed: int = int(res.get("elapsed_seasons", res.get("step", 0)))
	if planned <= 0 and not res.has("elapsed_seasons") and not res.has("step"):
		return 1.0
	if planned <= 1:
		return 1.08 if elapsed >= 1 else 0.96
	var frac: float = clampf(float(elapsed) / float(planned), 0.0, 1.0)
	return lerpf(0.96, 1.12, frac)


static func _alchemy_quality_tier(res: Dictionary) -> int:
	if res.has("quality"):
		return clampi(int(res.get("quality", 0)), 0, 5)
	if res.has("tier"):
		return clampi(int(res.get("tier", 0)), 0, 5)
	var events_raw: Variant = res.get("events", [])
	if events_raw is Array:
		for raw_ev in events_raw as Array:
			if raw_ev is Dictionary and str((raw_ev as Dictionary).get("kind", "")).strip_edges().to_lower() == "pill_brewed":
				var ev: Dictionary = raw_ev as Dictionary
				if ev.has("quality"):
					return clampi(int(ev.get("quality", 0)), 0, 5)
				if ev.has("tier"):
					return clampi(int(ev.get("tier", 0)), 0, 5)
	return 0


static func _is_alchemy_failed(res: Dictionary) -> bool:
	var outcome_kind: String = str(res.get("outcome_kind", "")).strip_edges().to_lower()
	if _ALCHEMY_FAIL_OUTCOMES.has(outcome_kind):
		return true
	if res.has("success") and not bool(res.get("success", true)):
		return true
	return false


static func _is_alchemy_crit(res: Dictionary) -> bool:
	if bool(res.get("crit", false)) or bool(res.get("alchemy_brew_crit", false)):
		return true
	if str(res.get("outcome_kind", "")).strip_edges().to_lower() == "crit":
		return true
	var events_raw: Variant = res.get("events", [])
	if events_raw is Array:
		for raw_ev in events_raw as Array:
			if raw_ev is Dictionary and str((raw_ev as Dictionary).get("kind", "")).strip_edges().to_lower() == "pill_brewed":
				if bool((raw_ev as Dictionary).get("crit", false)):
					return true
	return false


## Maps a pure-dict `ADR-0006` action name + result payload to canonical SFX/UI cues and plays them.
## Returns the ordered list of resolved cue IDs (even when audio files are absent, for unit testing).
func on_action_result(action: String, res: Dictionary) -> Array[String]:
	var cues: Array[String] = resolve_action_cues(action, res)
	var act: String = action.strip_edges().to_lower()
	var outcome_kind: String = str(res.get("outcome_kind", "")).strip_edges().to_lower()
	var style: Dictionary = _ACTION_STYLE_OVERRIDES.get(act, {}) as Dictionary
	var pitch_mult: float = float(style.get("pitch", 1.0))
	var vol_db: float = float(style.get("vol_db", 0.0))
	var ach_pitch_mult: float = 1.0
	if _REFINING_ACTIONS.has(act) and outcome_kind == "crit":
		pitch_mult = 1.08
	elif _ALCHEMY_ACTIONS.has(act) and not _is_alchemy_failed(res):
		var q_tier: int = _alchemy_quality_tier(res)
		if _is_alchemy_crit(res):
			pitch_mult = clampf(1.06 + 0.02 * float(q_tier), 1.06, 1.18)
			ach_pitch_mult = clampf(0.98 + 0.03 * float(q_tier), 0.96, 1.15)
		elif q_tier > 0:
			pitch_mult = clampf(1.0 + 0.015 * float(maxi(0, q_tier - 1)), 1.0, 1.08)
	elif _SEALING_STEP_ACTIONS.has(act):
		pitch_mult = resolve_seal_step_pitch(res)
	for cid in cues:
		var c_pitch: float = pitch_mult if cid != "achievement_unlock" else ach_pitch_mult
		var c_vol: float = vol_db if cid != "achievement_unlock" else 0.0
		if _UI_CUE_IDS.has(cid):
			play_ui(cid, c_pitch, c_vol)
		else:
			play_sfx(cid, c_pitch, c_vol)
	return cues


## Maps an array of pure-dict `ADR-0006` `result.events` entries to canonical SFX cues and plays them.
func on_session_events(events: Array) -> Array[String]:
	var cues: Array[String] = resolve_event_cues(events)
	for cid in cues:
		if _UI_CUE_IDS.has(cid):
			play_ui(cid)
		else:
			play_sfx(cid)
	return cues


const _OK_ACTION_CUES: Dictionary = {
	"end_season": "turn_settle",
	"advance_season": "turn_settle",
	"end_turn": "turn_settle",
	"end_playthrough": "turn_settle",
	"retire_peacefully": "sfx_gp_stage_complete",
	"attempt_ascension": "tribulation_start",
	"choose_tribulation_reward": "sfx_daodo_keystone_awaken",
	"refine": "craft_forge",
	"custom_forge": "craft_forge",
	"named_forge": "craft_forge",
	"tier_raise": "craft_forge",
	"commission_tier_raise": "craft_forge",
	"temper_affixes": "craft_forge",
	"elevate_grade": "craft_forge",
	"attune_natal": "craft_forge",
	"nurture": "craft_forge",
	"reattune_masterwork_art": "craft_forge",
	"discard_bound_artifact": "sfx_refine_crack_fail",
	"craft": "craft_pill",
	"craft_pill": "craft_pill",
	"brew": "craft_pill",
	"brew_pill": "craft_pill",
	"alchemy": "craft_pill",
	"use_item": "craft_pill",
	"set_combat_belt_pill": "craft_pill",
	"craft_talisman": "craft_talisman",
	"draw_talisman": "craft_talisman",
	"seal_phu_bao": "sfx_talisman_brush_seal",
	"inscribe_talisman": "sfx_talisman_brush_seal",
	"multi_begin": "sfx_talisman_brush_seal",
	"multi_step": "sfx_talisman_brush_seal",
	"multi_continue": "sfx_talisman_brush_seal",
	"multi_end": "sfx_respec_meridian_clear",
	"slot_talisman": "sfx_talisman_brush_seal",
	"learn": "sfx_way_unlock_guqin",
	"learn_blueprint": "sfx_way_unlock_guqin",
	"learn_talisman_pattern": "sfx_talisman_brush_seal",
	"learn_sect_diagram": "sfx_way_unlock_guqin",
	"learn_sect_cong_phap": "sfx_way_unlock_guqin",
	"raise_diagram": "craft_talisman",
	"formation_build": "sfx_way_unlock_guqin",
	"auction": "auction_bid",
	"auction_bid": "auction_bid",
	"auction_jump_bid": "auction_bid",
	"auction_proxy_bid": "auction_bid",
	"auction_enter": "event_open",
	"auction_leave": "window_close",
	"watch_auction": "auction_bid",
	"buy_bulk": "sfx_trade_spirit_stones",
	"sell_bulk": "sfx_trade_spirit_stones",
	"pawn_item": "sfx_trade_spirit_stones",
	"fence_shadow_item": "sfx_trade_spirit_stones",
	"buy_shadow_lot": "sfx_trade_spirit_stones",
	"sell_phu_bao_collector": "sfx_trade_spirit_stones",
	"barter_tier1": "sfx_trade_spirit_stones",
	"consign_auction_item": "sfx_trade_spirit_stones",
	"buy_showcase": "sfx_trade_spirit_stones",
	"buy_sect_starter_companion": "sfx_trade_spirit_stones",
	"buy_sect_treasury_item": "sfx_trade_spirit_stones",
	"commit_barter": "sfx_trade_spirit_stones",
	"collect_claim_box": "sfx_trade_spirit_stones",
	"tame": "beast_tame",
	"beast_tame": "beast_tame",
	"hatch": "beast_tame",
	"hatch_egg": "beast_tame",
	"hatch_beast": "beast_tame",
	"hatch_insect": "beast_tame",
	"advance_beast": "beast_tame",
	"evolve_swarm": "beast_tame",
	"bind_natal_beast": "beast_tame",
	"unbind_natal_beast": "sfx_respec_meridian_clear",
	"tend_beast": "beast_tame",
	"feed_beast_core": "beast_tame",
	"release_beast": "sfx_respec_meridian_clear",
	"cull_colony": "sfx_gp_setback",
	"disband_colony": "sfx_respec_meridian_clear",
	"equip": "tab_switch",
	"unequip": "tab_switch",
	"plant": "sfx_field_plant",
	"apply_plant_plan": "sfx_field_plant",
	"harvest": "sfx_field_harvest",
	"harvest_and_replant": "sfx_field_harvest",
	"mercy_spare": "sfx_mercy_spare",
	"mercy_execute": "sfx_mercy_execute",
	"abode_sleep": "turn_settle",
	"toggle_great_project_access": "sfx_gp_pledge",
	"pledge_great_project": "sfx_gp_pledge",
	"commission_own_great_project": "sfx_gp_pledge",
	"start_great_project_work": "sfx_gp_pledge",
	"set_wonder_priority": "sfx_gp_pledge",
	"place_diagram_art": "sfx_talisman_brush_seal",
	"place_diagram_preset_art": "sfx_talisman_brush_seal",
	"set_diagram": "sfx_talisman_brush_seal",
	"set_diagram_lay": "sfx_talisman_brush_seal",
	"set_diagram_preset": "sfx_talisman_brush_seal",
	"set_diagram_preset_lay": "sfx_talisman_brush_seal",
	"set_slot": "sfx_talisman_brush_seal",
	"set_talisman_guard": "sfx_talisman_brush_seal",
	"set_art_guard": "sfx_talisman_brush_seal",
	"reorder_plain_art": "sfx_talisman_brush_seal",
	"set_fight_prep_talisman": "sfx_talisman_brush_seal",
	"set_fight_prep_choice": "tab_switch",
	"set_prep_choice_preset": "tab_switch",
	"apply_advisor_prep_preset": "sfx_talisman_brush_seal",
	"set_phu_bao_blind_auto_arm": "sfx_talisman_brush_seal",
	"set_phu_bao_safety_latch": "slider_tick",
	"set_retreat_wake_prefs": "slider_tick",
	"set_si_chosen_tag": "tab_switch",
	"toggle_utility_talisman": "sfx_talisman_brush_seal",
	"toggle_beast_active": "beast_tame",
	"set_beast_active": "beast_tame",
	"set_colony_deploy": "beast_tame",
	"set_colony_mode": "beast_tame",
	"set_colony_breed_target": "beast_tame",
	"set_colony_stone_substitute": "sfx_trade_spirit_stones",
	"reorder_colony": "beast_tame",
	"rename_beast": "event_open",
	"travel_place": "turn_settle",
	"person_travel": "turn_settle",
	"teleport": "sfx_talisman_brush_seal",
	"blink": "sfx_talisman_brush_seal",
	"search": "event_open",
	"scavenge_ruin": "event_open",
	"dispatch_disciple_errand": "event_open",
	"corroborate_discovery_clue": "event_open",
	"discard_discovery_clue": "sfx_respec_meridian_clear",
	"track_set_rumor": "event_open",
	"cancel_sealing_job": "sfx_respec_meridian_clear",
	"cancel_auction_consignment": "sfx_trade_spirit_stones",
	"appraise_barter": "sfx_trade_spirit_stones",
	"choose": "event_open",
	"tree_step": "sfx_daodo_mark_allocate",
	"tree_apply": "sfx_daodo_mark_allocate",
	"allocate_dao_do_plan": "sfx_daodo_mark_allocate",
	"side_tree_apply": "sfx_daodo_mark_allocate",
	"tree_mastery_apply": "sfx_daodo_notable_unlock",
	"tree_choose_start": "sfx_daodo_keystone_awaken",
	"commit_perk": "sfx_daodo_keystone_awaken",
	"way_apply": "sfx_way_unlock_guqin",
	"way_unlock": "sfx_way_unlock_guqin",
	"way_pick_glimpse": "sfx_way_unlock_guqin",
	"glimpse_dao_way": "sfx_way_unlock_guqin",
	"way_reroll_glimpse": "sfx_respec_meridian_clear",
	"reroll_dao_way": "sfx_respec_meridian_clear",
	"tree_unallocate": "sfx_respec_meridian_clear",
	"side_tree_unallocate": "sfx_respec_meridian_clear",
	"unallocate_mastery": "sfx_respec_meridian_clear",
	"unallocate_way_node": "sfx_respec_meridian_clear",
	"respec": "sfx_respec_meridian_clear",
	"respec_subtree": "sfx_respec_meridian_clear",
	"dao_do_respec": "sfx_respec_meridian_clear",
	"meditate_heart_demon": "sfx_respec_meridian_clear",
	"promote": "sfx_sect_rank_bell",
	"claim_sect_head_succession": "sfx_sect_rank_bell",
	"challenge_for_sect_head": "combat_start",
	"enter_evergreen_tournament": "combat_start",
	"sect_diplomacy_action": "sfx_sect_rank_bell",
	"use_sect_lever_dial": "sfx_sect_rank_bell",
	"use_sect_lever_vassal": "sfx_sect_rank_bell",
	"use_sect_lever_petition_thien_xu": "sfx_sect_rank_bell",
	"pin_sovereign_priority": "sfx_sect_rank_bell",
	"use_sovereign_treasury_copay": "sfx_trade_spirit_stones",
	"atone_sect_expulsion": "sfx_mercy_spare",
	"join_sect": "sfx_gp_pledge",
	"leave_sect": "sfx_gp_setback",
	"dao_companion": "sfx_dao_companion_guzheng",
	"dao_lu": "sfx_dao_companion_guzheng",
	"bond_dao_lu": "sfx_dao_companion_guzheng",
	"form_dao_companion": "sfx_dao_companion_guzheng",
	"co_reside_dao_lu": "sfx_dao_companion_guzheng",
	"call_sworn_sibling_help": "sfx_dao_companion_guzheng",
	"adopt_disciple_as_child": "sfx_dao_companion_guzheng",
	"quest_accept": "event_open",
	"quest_decline": "window_close",
	"quest_abandon": "sfx_gp_setback",
	"quest_drop": "sfx_gp_setback",
	"quest_mission": "event_open",
	"quest_start_stage": "event_open",
	"quest_ask_work": "event_open",
	"quest_deliver": "sfx_gp_stage_complete",
	"open_abode": "sfx_gp_stage_complete",
	"take_residence": "sfx_gp_pledge",
	"raise_abode": "sfx_gp_stage_complete",
	"claim_abode": "sfx_gp_pledge",
	"build_work": "sfx_gp_pledge",
	"fund_building": "sfx_gp_pledge",
	"succeed_heir": "sfx_gp_stage_complete",
	"succeed_rebirth": "sfx_gp_stage_complete",
	"enter_observer_mode": "sfx_way_unlock_guqin",
	"enable_sandbox_mode": "sfx_daodo_keystone_awaken",
	"detach_to_observer": "sfx_way_unlock_guqin",
	"finalize_sandbox_death": "turn_settle",
	"observer_step": "turn_settle",
	"observer_set_watch": "tab_switch",
	"observer_pin_replay": "sfx_talisman_brush_seal",
	"observer_refresh_ratings": "tab_switch",
	"god_mode_op": "sfx_daodo_notable_unlock",
	"divine_commit": "sfx_sect_rank_bell",
	"possess_npc": "sfx_daodo_keystone_awaken",
	"replay_spectator_fight": "combat_start",
}
const _SIMPLE_EVENT_CUES: Dictionary = {
	"tribulation_wave": "tribulation_wave",
	"tribulation_pass": "tribulation_pass",
	"tribulation_fail": "tribulation_fail",
	"minor_stage_up": "sfx_daodo_notable_unlock",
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
	"phu_bao_sealed": "sfx_talisman_brush_seal",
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
	"dao_lu": "sfx_dao_companion_guzheng",
	"dao_companion": "sfx_dao_companion_guzheng",
	"interaction_bond_dao_lu": "sfx_dao_companion_guzheng",
	"way_unlock": "sfx_way_unlock_guqin",
	"plant": "sfx_field_plant",
	"field_plant": "sfx_field_plant",
	"harvest": "sfx_field_harvest",
	"field_harvest": "sfx_field_harvest",
	"mercy_spare": "sfx_mercy_spare",
	"mercy_execute": "sfx_mercy_execute",
	"sect_diplomacy": "sfx_sect_rank_bell",
	"divine_commit": "sfx_sect_rank_bell",
	"divine_intervention": "sfx_sect_rank_bell",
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
	if act in ["breakthrough", "attempt_breakthrough"]:
		if (
			not seen.has("breakthrough_success")
			and not seen.has("breakthrough_fail")
			and not seen.has("tribulation_start")
		):
			_append_unique(out, seen, "breakthrough_success" if ok else "breakthrough_fail")
	elif act == "attempt_ascension":
		if (
			ok
			and not seen.has("breakthrough_success")
			and not seen.has("breakthrough_fail")
			and not seen.has("tribulation_start")
			and not seen.has("tribulation_pass")
			and not seen.has("tribulation_fail")
		):
			if bool(res.get("ascended", false)) or bool(res.get("survived", false)):
				_append_unique(out, seen, "breakthrough_success")
			elif res.has("survived") and not bool(res.get("survived", true)):
				_append_unique(out, seen, "tribulation_fail")
			else:
				_append_unique(out, seen, "tribulation_start")
	elif act in ["tribulation", "start_tribulation"]:
		_append_unique(out, seen, "tribulation_start")
	elif act in ["combat", "fight", "spar", "practice_fight", "person_fight"]:
		if not seen.has("combat_win") and not seen.has("combat_loss"):
			_append_unique(out, seen, "combat_start")
	elif ok and act in ["tree_step", "tree_apply", "allocate_dao_do_plan", "side_tree_apply"]:
		_append_unique(out, seen, _resolve_daodo_cue(res))
	elif ok and act == "tree_mastery_apply":
		var mastery_cue: String = _resolve_daodo_cue(res)
		_append_unique(
			out,
			seen,
			"sfx_daodo_keystone_awaken" if mastery_cue == "sfx_daodo_keystone_awaken" else "sfx_daodo_notable_unlock"
		)
	elif ok and act in ["interact", "person_verb"]:
		var accepted: bool = bool(res.get("accepted", true))
		var bond_k: String = str(res.get("bond", "")).strip_edges().to_lower()
		var verb_k: String = str(res.get("verb", res.get("verb_id", ""))).strip_edges().to_lower()
		var trade_act: String = str(res.get("trade_action", "")).strip_edges().to_lower()
		var has_trade_transfer: bool = (
			res.has("price")
			or res.has("item_id")
			or res.has("given_ids")
			or res.has("received_ids")
		)
		var is_npc_trade: bool = (
			accepted
			and trade_act != "browse"
			and (
				(verb_k == "trade" and (has_trade_transfer or trade_act in ["buy", "sell", "barter"]))
				or ((res.has("offer") or res.has("barter_offer")) and has_trade_transfer)
			)
		)
		if accepted and bond_k in ["dao_lu", "dao_companion"]:
			_append_unique(out, seen, "sfx_dao_companion_guzheng")
		elif is_npc_trade:
			_append_unique(out, seen, "sfx_trade_spirit_stones")
	elif ok and _REFINING_ACTIONS.has(act):
		var outcome_kind: String = str(res.get("outcome_kind", "")).strip_edges().to_lower()
		if _REFINING_FAIL_OUTCOMES.has(outcome_kind):
			_append_unique(out, seen, "sfx_refine_crack_fail")
		else:
			_append_unique(out, seen, "craft_forge")
			if outcome_kind == "crit":
				_append_unique(out, seen, "achievement_unlock")
	elif ok and _ALCHEMY_ACTIONS.has(act):
		if _is_alchemy_failed(res):
			out.erase("craft_pill")
			seen.erase("craft_pill")
			_append_unique(out, seen, "sfx_refine_crack_fail")
		else:
			_append_unique(out, seen, "craft_pill")
			if _is_alchemy_crit(res):
				_append_unique(out, seen, "achievement_unlock")
	elif ok and _SEALING_STEP_ACTIONS.has(act):
		var is_done: bool = bool(res.get("done", false))
		if is_done and res.has("success"):
			if bool(res.get("success", false)):
				_append_unique(out, seen, "craft_talisman")
			else:
				out.erase("sfx_talisman_brush_seal")
				seen.erase("sfx_talisman_brush_seal")
				_append_unique(out, seen, "sfx_refine_crack_fail")
		else:
			_append_unique(out, seen, "sfx_talisman_brush_seal")
	elif ok and act in ["auction", "auction_bid", "auction_jump_bid", "auction_proxy_bid", "auction_pass"]:
		var won_lot: bool = bool(res.get("player_won", false))
		var st_raw: Variant = res.get("settlement", null)
		if not won_lot and st_raw is Dictionary:
			var st_d: Dictionary = st_raw as Dictionary
			if str(st_d.get("status", "")).strip_edges().to_lower() == "sold":
				var pid: String = str(res.get("player_id", "")).strip_edges()
				won_lot = bool(st_d.get("player_won", false)) or (pid != "" and str(st_d.get("winner_id", "")) == pid)
		if won_lot:
			_append_unique(out, seen, "auction_won")
		elif act != "auction_pass":
			_append_unique(out, seen, "auction_bid")
	elif ok and act in ["mercy", "choose_mercy"]:
		var mercy_killed: bool = (
			bool(res.get("kill", false))
			or bool(res.get("killed", false))
			or bool(res.get("executed", false))
			or str(res.get("choice", res.get("verdict", ""))).strip_edges().to_lower() in ["kill", "execute", "slay"]
		)
		_append_unique(out, seen, "sfx_mercy_execute" if mercy_killed else "sfx_mercy_spare")
	elif ok and _OK_ACTION_CUES.has(act):
		if act != "choose" or (not seen.has("sfx_mercy_execute") and not seen.has("sfx_mercy_spare")):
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
			"mercy", "choose_mercy":
				var ev_killed: bool = (
					bool(ev.get("kill", false))
					or bool(ev.get("killed", false))
					or bool(ev.get("executed", false))
					or str(ev.get("choice", ev.get("verdict", ev.get("outcome", "")))).strip_edges().to_lower()
					in ["kill", "execute", "slay"]
				)
				_append_unique(out, seen, "sfx_mercy_execute" if ev_killed else "sfx_mercy_spare")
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
	pool: Array[AudioStreamPlayer],
	is_sfx: bool,
	cache_key: String,
	files: PackedStringArray,
	meta: Dictionary,
	pitch_mult: float = 1.0,
	volume_offset_db: float = 0.0
) -> bool:
	if pool.is_empty() or files.is_empty():
		return false
	var chosen_path: String = _pick_variant(cache_key, files)
	var stream: AudioStream = _load_cached_stream(chosen_path)
	if stream == null:
		return false
	var player: AudioStreamPlayer = _acquire_player(pool, is_sfx)
	if player == null:
		return false
	player.stream = stream
	player.volume_db = clampf(
		float(meta.get("volume_db", 0.0)) + _safe_db(volume_offset_db, 0.0),
		AudioBusController.MIN_DB,
		MAX_AMBIENCE_VOLUME_DB
	)
	var jitter: float = maxf(0.0, float(meta.get("pitch_jitter", 0.0)))
	var base_pitch: float = clampf(pitch_mult, 0.25, 4.0)
	var p_scale: float = clampf(
		base_pitch * ((1.0 + _rng.randf_range(-jitter, jitter)) if jitter > 0.0 else 1.0), 0.25, 4.0
	)
	player.pitch_scale = p_scale
	_last_played_pitch_scale = p_scale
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
	_kill_ambience_duck_tween()


func _kill_ambience_duck_tween() -> void:
	if _ambience_duck_tween != null and _ambience_duck_tween.is_valid():
		_ambience_duck_tween.kill()
	_ambience_duck_tween = null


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
	var stream: AudioStream = _load_cached_stream(next_path)
	if stream == null:
		return
	_enable_ambience_loop(stream)
	_active_ambience_path = next_path
	var player: AudioStreamPlayer = _ambience_players[slot]
	player.stream = stream
	player.volume_db = effective_ambience_volume_db()
	if is_inside_tree():
		player.play()


# --- Global UI Control Audio Binder (MP-13 / SJ-02) -------------------------------------------------------------------


func _attach_ui_subtree(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	_attach_ui_node(node)
	for child in node.get_children():
		_attach_ui_subtree(child)


func _on_tree_node_added(node: Node) -> void:
	if _bound_ui_root == null or not is_instance_valid(_bound_ui_root):
		unbind_ui_tree()
		return
	if node == _bound_ui_root or _bound_ui_root.is_ancestor_of(node):
		_attach_ui_node(node)


func _connect_bound_signal(node: Node, nid: int, sig_name: StringName, cb: Callable) -> void:
	if not node.is_connected(sig_name, cb):
		node.connect(sig_name, cb)
		var arr: Array = _bound_ui_entries.get(nid, []) as Array
		arr.append({"sig": sig_name, "cb": cb})
		_bound_ui_entries[nid] = arr


## Compacts freed controls out of `_bound_ui_entries`, `_dragging_sliders`, `_spin_interacted_ms`, and `_holding_spinboxes`.
## Returns the number of dead entries removed.
func prune_dead_ui_entries() -> int:
	var dead_nids: Array[int] = []
	for raw_nid in _bound_ui_entries:
		var eid: int = int(raw_nid)
		var obj: Object = instance_from_id(eid)
		if obj == null or not is_instance_valid(obj):
			dead_nids.append(eid)
	for eid in dead_nids:
		_bound_ui_entries.erase(eid)
		_dragging_sliders.erase(eid)
		_spin_interacted_ms.erase(eid)
		_holding_spinboxes.erase(eid)
	var dead_sliders: Array[int] = []
	for raw_sid in _dragging_sliders:
		var sid: int = int(raw_sid)
		var sobj: Object = instance_from_id(sid)
		if sobj == null or not is_instance_valid(sobj):
			dead_sliders.append(sid)
	for sid in dead_sliders:
		_dragging_sliders.erase(sid)
	var dead_spins: Array[int] = []
	for raw_spid in _spin_interacted_ms:
		var spid: int = int(raw_spid)
		var spobj: Object = instance_from_id(spid)
		if spobj == null or not is_instance_valid(spobj):
			dead_spins.append(spid)
	for spid in dead_spins:
		_spin_interacted_ms.erase(spid)
	var dead_holds: Array[int] = []
	for raw_hid in _holding_spinboxes:
		var hid: int = int(raw_hid)
		var hobj: Object = instance_from_id(hid)
		if hobj == null or not is_instance_valid(hobj):
			dead_holds.append(hid)
	for hid in dead_holds:
		_holding_spinboxes.erase(hid)
	return dead_nids.size()


func _on_bound_node_exiting(node_id: int) -> void:
	_dragging_sliders.erase(node_id)
	_spin_interacted_ms.erase(node_id)
	_holding_spinboxes.erase(node_id)
	var obj: Object = instance_from_id(node_id)
	var obj_valid: bool = obj != null and is_instance_valid(obj)
	var conns_raw: Variant = _bound_ui_entries.get(node_id, null)
	if conns_raw is Array:
		if obj_valid:
			for entry in conns_raw as Array:
				if not (entry is Dictionary):
					continue
				var sig_name: StringName = (entry as Dictionary).get("sig", &"") as StringName
				var cb: Callable = (entry as Dictionary).get("cb", Callable()) as Callable
				if sig_name != &"" and cb.is_valid() and obj.is_connected(sig_name, cb):
					obj.disconnect(sig_name, cb)
		_bound_ui_entries.erase(node_id)
	if obj_valid and obj.has_meta(_UI_AUDIO_BOUND_META):
		obj.remove_meta(_UI_AUDIO_BOUND_META)


func _attach_ui_node(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var is_btn: bool = node is BaseButton
	var is_tab_c: bool = not is_btn and node is TabContainer
	var is_tab_b: bool = not is_btn and not is_tab_c and node is TabBar and not (node.get_parent() is TabContainer)
	var is_slider: bool = not is_btn and not is_tab_c and not is_tab_b and node is Slider
	var is_spin: bool = not is_btn and not is_tab_c and not is_tab_b and not is_slider and node is SpinBox
	if not (is_btn or is_tab_c or is_tab_b or is_slider or is_spin):
		return
	if node.has_meta(_UI_AUDIO_BOUND_META):
		return
	var nid: int = node.get_instance_id()
	node.set_meta(_UI_AUDIO_BOUND_META, true)
	if is_btn:
		_connect_bound_signal(node, nid, &"pressed", _on_bound_button_pressed.bind(nid))
	elif is_tab_c:
		_connect_bound_signal(node, nid, &"tab_changed", _on_bound_tab_changed.bind(nid))
	elif is_tab_b:
		_connect_bound_signal(node, nid, &"tab_changed", _on_bound_tab_changed.bind(nid))
	elif is_slider:
		_connect_bound_signal(node, nid, &"drag_started", _on_bound_slider_drag_started.bind(nid))
		_connect_bound_signal(node, nid, &"drag_ended", _on_bound_slider_drag_ended.bind(nid))
		_connect_bound_signal(node, nid, &"value_changed", _on_bound_slider_value_changed.bind(nid))
	elif is_spin:
		_connect_bound_signal(node, nid, &"gui_input", _on_bound_spinbox_gui_input.bind(nid))
		_connect_bound_signal(node, nid, &"value_changed", _on_bound_spinbox_value_changed.bind(nid))
		_connect_bound_signal(node, nid, &"hidden", _on_bound_spinbox_hidden.bind(nid))
	_connect_bound_signal(node, nid, &"tree_exiting", _on_bound_node_exiting.bind(nid))


static func _is_ui_audio_silent(node: Node) -> bool:
	var cur: Node = node
	var depth: int = 0
	while cur != null and depth < 6:
		if cur.has_meta(UI_AUDIO_SILENT_META) and bool(cur.get_meta(UI_AUDIO_SILENT_META)):
			return true
		cur = cur.get_parent()
		depth += 1
	return false


static func _is_slider_keyboard_input(sl: Slider) -> bool:
	if not sl.has_focus():
		return false
	return (
		Input.is_key_pressed(KEY_LEFT)
		or Input.is_key_pressed(KEY_RIGHT)
		or Input.is_key_pressed(KEY_UP)
		or Input.is_key_pressed(KEY_DOWN)
		or Input.is_key_pressed(KEY_HOME)
		or Input.is_key_pressed(KEY_END)
		or Input.is_key_pressed(KEY_PAGEUP)
		or Input.is_key_pressed(KEY_PAGEDOWN)
	)


func _on_bound_button_pressed(node_id: int) -> void:
	if _bound_ui_root == null or not is_instance_valid(_bound_ui_root):
		return
	var ctrl: Control = instance_from_id(node_id) as Control
	if ctrl == null or not is_instance_valid(ctrl) or _is_ui_audio_silent(ctrl):
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_button_ms < DEFAULT_BUTTON_COOLDOWN_MS:
		return
	_last_button_ms = now_ms
	var cue_name: String = str(ctrl.get_meta(UI_AUDIO_CUE_META, "button_click"))
	if cue_name != "":
		play_ui(cue_name)


func _on_bound_tab_changed(_tab: int, node_id: int) -> void:
	if _bound_ui_root == null or not is_instance_valid(_bound_ui_root):
		return
	var ctrl: Control = instance_from_id(node_id) as Control
	if ctrl == null or not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree() or _is_ui_audio_silent(ctrl):
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_tab_ms < DEFAULT_BUTTON_COOLDOWN_MS:
		return
	_last_tab_ms = now_ms
	play_ui("tab_switch")


func _on_bound_slider_drag_started(node_id: int) -> void:
	if _bound_ui_root == null or not is_instance_valid(_bound_ui_root):
		return
	_dragging_sliders[node_id] = true


func _on_bound_slider_drag_ended(_changed: bool, node_id: int) -> void:
	_dragging_sliders.erase(node_id)


func _on_bound_slider_value_changed(_value: float, node_id: int) -> void:
	if _bound_ui_root == null or not is_instance_valid(_bound_ui_root):
		return
	var sl: Slider = instance_from_id(node_id) as Slider
	if sl == null or not is_instance_valid(sl) or not sl.editable or not sl.is_visible_in_tree() or _is_ui_audio_silent(sl):
		return
	var interactive: bool = _dragging_sliders.has(node_id) or _is_slider_keyboard_input(sl)
	if not interactive:
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_slider_ms < DEFAULT_SLIDER_COOLDOWN_MS:
		return
	_last_slider_ms = now_ms
	play_ui("slider_tick")


static func _is_spinbox_keyboard_input(sb: SpinBox) -> bool:
	var le: LineEdit = sb.get_line_edit()
	if not sb.has_focus() and (le == null or not le.has_focus()):
		return false
	return (
		Input.is_key_pressed(KEY_UP)
		or Input.is_key_pressed(KEY_DOWN)
		or Input.is_key_pressed(KEY_PAGEUP)
		or Input.is_key_pressed(KEY_PAGEDOWN)
		or Input.is_key_pressed(KEY_ENTER)
		or Input.is_key_pressed(KEY_KP_ENTER)
	)


func _on_bound_spinbox_hidden(node_id: int) -> void:
	_holding_spinboxes.erase(node_id)


func _on_bound_spinbox_gui_input(ev: InputEvent, node_id: int) -> void:
	if _bound_ui_root == null or not is_instance_valid(_bound_ui_root):
		return
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev as InputEventMouseButton
		_spin_interacted_ms[node_id] = Time.get_ticks_msec()
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_holding_spinboxes[node_id] = true
			else:
				_holding_spinboxes.erase(node_id)
	elif ev is InputEventKey:
		_spin_interacted_ms[node_id] = Time.get_ticks_msec()


func _on_bound_spinbox_value_changed(_value: float, node_id: int) -> void:
	if _bound_ui_root == null or not is_instance_valid(_bound_ui_root):
		return
	var sb: SpinBox = instance_from_id(node_id) as SpinBox
	if sb == null or not is_instance_valid(sb) or not sb.editable or not sb.is_visible_in_tree() or _is_ui_audio_silent(sb):
		return
	var now_ms: int = Time.get_ticks_msec()
	var recent_input: bool = now_ms - int(_spin_interacted_ms.get(node_id, -1000)) <= 200
	var held_arrow: bool = _holding_spinboxes.has(node_id)
	if not recent_input and not held_arrow and not _is_spinbox_keyboard_input(sb):
		return
	if now_ms - _last_slider_ms < DEFAULT_SLIDER_COOLDOWN_MS:
		return
	_last_slider_ms = now_ms
	play_ui("slider_tick")
