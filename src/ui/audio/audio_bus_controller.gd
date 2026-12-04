class_name AudioBusController
extends RefCounted
## Pure Presentation audio bus volume & mute controller (System #38 Audio, ADR-0006).
## Maps [PlayerSettings] percentage sliders (`0–100`) and mute toggle onto Godot's
## `AudioServer` buses (`Master`, `Music`, `Ambience`, `SFX`, `UI`). Headless and
## dummy-audio-driver safe: checks `bus_idx >= 0` before every `AudioServer` write.

## Silence floor in decibels applied at 0% volume.
const MIN_DB: float = -80.0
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
		var idx: int = AudioServer.get_bus_index(StringName(bus_name))
		if idx < 0:
			continue
		var pct: float = clampf(float(volumes.get(bus_name, 80.0)), 0.0, 100.0)
		AudioServer.set_bus_volume_db(idx, percent_to_db(pct))
		var bus_muted: bool = pct <= 0.0 or (_master_muted and bus_name == "Master")
		AudioServer.set_bus_mute(idx, bus_muted)


## Sets a single bus volume percentage `[0.0, 100.0]` safely when the bus exists.
func set_bus_volume_pct(bus_name: String, pct: float) -> void:
	var idx: int = AudioServer.get_bus_index(StringName(bus_name))
	if idx < 0:
		return
	var safe_pct: float = 0.0 if (is_nan(pct) or is_inf(pct)) else pct
	var clamped: float = clampf(safe_pct, 0.0, 100.0)
	AudioServer.set_bus_volume_db(idx, percent_to_db(clamped))
	var bus_muted: bool = (clamped <= 0.0) or (_master_muted and bus_name == "Master")
	AudioServer.set_bus_mute(idx, bus_muted)


## Sets mute state on the `Master` bus safely when present.
func set_master_mute(muted: bool) -> void:
	_master_muted = muted
	var idx: int = AudioServer.get_bus_index(&"Master")
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, muted)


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
