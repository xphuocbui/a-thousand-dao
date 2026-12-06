class_name AudioBusController
extends RefCounted
## Pure Presentation audio bus volume & mute controller (System #38 Audio, ADR-0006).
## Maps [PlayerSettings] percentage sliders (`0–100`) and mute toggle onto Godot's
## `AudioServer` buses (`Master`, `Music`, `Ambience`, `SFX`, `UI`). Headless and
## dummy-audio-driver safe: checks `bus_idx >= 0` before every `AudioServer` write.

## Silence floor in decibels applied at 0% volume.
const MIN_DB: float = -80.0
## Deepest allowed temporary music ducking offset in decibels.
const MIN_DUCK_DB: float = -12.0
## Maximum (no-op) music ducking offset in decibels.
const MAX_DUCK_DB: float = 0.0
## Fraction of duck duration spent holding full duck depth before smoothly releasing to `0.0 dB`.
const DUCK_HOLD_RATIO: float = 0.6
## Canonical bus names in layout order.
const BUS_NAMES: Array[String] = ["Master", "Music", "Ambience", "SFX", "UI"]
## Mapping from bus name to its [PlayerSettings] percentage key.
const BUS_SETTING_KEYS: Dictionary = {
	"Master": "audio_master",
	"Music": "audio_music",
	"Ambience": "audio_ambience",
	"SFX": "audio_sfx",
	"UI": "audio_ui",
}


var _master_muted: bool = false
var _has_music_base: bool = false
var _music_base_pct: float = 80.0
var _music_base_db: float = 0.0
var _music_duck_db: float = 0.0
var _music_duck_peak_db: float = 0.0
var _music_duck_hold_left: float = 0.0
var _music_duck_release_total: float = 0.0
var _music_duck_release_left: float = 0.0


## Converts a `[0.0, 100.0]` percentage slider value to decibels (`-80.0` at `<= 0.0`).
static func percent_to_db(pct: float) -> float:
	if is_nan(pct) or is_inf(pct) or pct <= 0.0:
		return MIN_DB
	return linear_to_db(clampf(pct / 100.0, 0.0001, 1.0))


## Applies `audio_mute` and all per-bus volume keys from [param settings] to `AudioServer`.
func apply_settings(settings: PlayerSettings) -> void:
	if settings == null:
		return
	var muted: bool = bool(settings.value("audio_mute")) if not settings.def("audio_mute").is_empty() else false
	var levels: Dictionary = {}
	for bus_name in BUS_NAMES:
		var key: String = str(BUS_SETTING_KEYS.get(bus_name, ""))
		var pct: float = 80.0
		if key != "" and not settings.def(key).is_empty():
			pct = float(settings.value(key))
		levels[bus_name] = pct
	apply_levels(muted, levels)


## Applies explicit [param muted] state and bus percentage map `{bus_name: pct}` to `AudioServer`.
func apply_levels(muted: bool, volumes: Dictionary) -> void:
	_master_muted = muted
	for bus_name in BUS_NAMES:
		var pct: float = clampf(float(volumes.get(bus_name, 80.0)), 0.0, 100.0)
		if bus_name == "Music":
			_has_music_base = true
			_music_base_pct = pct
			_music_base_db = percent_to_db(pct)
		var idx: int = AudioServer.get_bus_index(StringName(bus_name))
		if idx < 0:
			continue
		var effective_db: float = _effective_music_db() if bus_name == "Music" else percent_to_db(pct)
		AudioServer.set_bus_volume_db(idx, effective_db)
		var bus_muted: bool = pct <= 0.0 or (_master_muted and bus_name == "Master")
		AudioServer.set_bus_mute(idx, bus_muted)


## Sets a single bus volume percentage `[0.0, 100.0]` safely when the bus exists.
func set_bus_volume_pct(bus_name: String, pct: float) -> void:
	var safe_pct: float = 0.0 if (is_nan(pct) or is_inf(pct)) else pct
	var clamped: float = clampf(safe_pct, 0.0, 100.0)
	if bus_name == "Music":
		_has_music_base = true
		_music_base_pct = clamped
		_music_base_db = percent_to_db(clamped)
	var idx: int = AudioServer.get_bus_index(StringName(bus_name))
	if idx < 0:
		return
	var effective_db: float = _effective_music_db() if bus_name == "Music" else percent_to_db(clamped)
	AudioServer.set_bus_volume_db(idx, effective_db)
	var bus_muted: bool = (clamped <= 0.0) or (_master_muted and bus_name == "Master")
	AudioServer.set_bus_mute(idx, bus_muted)


## Sets mute state on the `Master` bus safely when present.
func set_master_mute(muted: bool) -> void:
	_master_muted = muted
	var idx: int = AudioServer.get_bus_index(&"Master")
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, muted)


## Temporarily ducks the `"Music"` bus by [param duck_db] (clamped to `[-12.0, 0.0]`) additively
## on top of the user's configured Music volume, holding briefly and smoothly restoring to `0.0 dB`
## over [param duration_sec] via [method step_duck].
func duck_music(duck_db: float, duration_sec: float) -> void:
	var safe_db: float = 0.0 if (is_nan(duck_db) or is_inf(duck_db)) else clampf(duck_db, MIN_DUCK_DB, MAX_DUCK_DB)
	var safe_dur: float = 0.0 if (is_nan(duration_sec) or is_inf(duration_sec)) else maxf(0.0, duration_sec)
	if safe_db >= 0.0 or safe_dur <= 0.0:
		restore_music_duck()
		return
	_ensure_music_base_captured()
	var target_db: float = minf(_music_duck_db, safe_db) if is_music_ducked() else safe_db
	var prev_remaining: float = _music_duck_hold_left + _music_duck_release_left
	var total_dur: float = maxf(prev_remaining, safe_dur)
	_music_duck_db = target_db
	_music_duck_peak_db = target_db
	_music_duck_hold_left = total_dur * DUCK_HOLD_RATIO
	_music_duck_release_total = maxf(0.001, total_dur * (1.0 - DUCK_HOLD_RATIO))
	_music_duck_release_left = _music_duck_release_total
	_apply_music_bus_volume()


## Immediately cancels any active music ducking and restores the exact user `"Music"` bus volume.
func restore_music_duck() -> void:
	var was_ducked: bool = is_music_ducked() or _music_duck_hold_left > 0.0 or _music_duck_release_left > 0.0
	_music_duck_db = 0.0
	_music_duck_peak_db = 0.0
	_music_duck_hold_left = 0.0
	_music_duck_release_total = 0.0
	_music_duck_release_left = 0.0
	if was_ducked:
		_apply_music_bus_volume()


## Advances active music ducking hold/release envelope by [param delta] seconds, smoothly restoring
## the `"Music"` bus volume back to `0.0 dB` offset when complete.
func step_duck(delta: float) -> void:
	if is_nan(delta) or is_inf(delta) or delta <= 0.0:
		return
	if not is_music_ducked() and _music_duck_hold_left <= 0.0 and _music_duck_release_left <= 0.0:
		return
	var rem: float = delta
	if _music_duck_hold_left > 0.0:
		var hold_used: float = minf(_music_duck_hold_left, rem)
		_music_duck_hold_left -= hold_used
		rem -= hold_used
	if rem > 0.0 and _music_duck_release_left > 0.0:
		_music_duck_release_left = maxf(0.0, _music_duck_release_left - rem)
		if _music_duck_release_left <= 0.0:
			_music_duck_db = 0.0
			_music_duck_peak_db = 0.0
			_music_duck_release_total = 0.0
		else:
			var frac: float = clampf(_music_duck_release_left / maxf(0.001, _music_duck_release_total), 0.0, 1.0)
			_music_duck_db = _music_duck_peak_db * frac
	elif _music_duck_hold_left <= 0.0 and _music_duck_release_left <= 0.0:
		_music_duck_db = 0.0
		_music_duck_peak_db = 0.0
		_music_duck_release_total = 0.0
	_apply_music_bus_volume()


## Returns the current temporary `"Music"` bus ducking offset in decibels (`<= 0.0`).
func current_music_duck_db() -> float:
	return _music_duck_db


## Returns true while temporary `"Music"` bus ducking is actively attenuating the bus.
func is_music_ducked() -> bool:
	return _music_duck_db < -0.0001


func _ensure_music_base_captured() -> void:
	if _has_music_base:
		return
	_has_music_base = true
	var idx: int = AudioServer.get_bus_index(&"Music")
	if idx >= 0:
		_music_base_db = AudioServer.get_bus_volume_db(idx)
		_music_base_pct = 0.0 if _music_base_db <= MIN_DB + 0.001 else 100.0
	else:
		_music_base_pct = 80.0
		_music_base_db = percent_to_db(80.0)


func _effective_music_db() -> float:
	if _music_base_pct <= 0.0 or _music_base_db <= MIN_DB + 0.001:
		return MIN_DB
	return maxf(MIN_DB, _music_base_db + _music_duck_db)


func _apply_music_bus_volume() -> void:
	if not _has_music_base:
		return
	var idx: int = AudioServer.get_bus_index(&"Music")
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, _effective_music_db())


## Returns a read-only diagnostic snapshot of each known bus's current `volume_db` and `mute` flag.
func snapshot() -> Dictionary:
	var out: Dictionary = {}
	for bus_name in BUS_NAMES:
		var idx: int = AudioServer.get_bus_index(StringName(bus_name))
		if idx < 0:
			continue
		out[bus_name] = {
			"index": idx,
			"volume_db": AudioServer.get_bus_volume_db(idx),
			"mute": AudioServer.is_bus_mute(idx),
		}
	return out
