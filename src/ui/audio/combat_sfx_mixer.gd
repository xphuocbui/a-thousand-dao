class_name CombatSfxMixer
extends Node
## Pure Presentation layered combat SFX mixer (System #38 Audio, ADR-0006, ADR-0012).
## Reads `assets/data/sfx_recipes.json`, schedules multi-layer combat stems (`cast`, `elem`,
## `impact`, `resonance`), bespoke Tier-2 and Tier-3 hero clips, unique ward cues, and
## companion beast/swarm strikes with millisecond offsets, pitch curves, `±3%` micro-pitch
## jitter, anti-spam cooldowns (`40–60 ms`), hard polyphony capping (`<= 6` simultaneous
## voices), speed compression (`1×`/`2×`/`4×`), scrub-safety silence, and temporary Tier-3
## music bus ducking via [AudioManager].
##
## Strictly zero simulation imports, zero game-state mutation, and zero global/simulation RNG
## draws (uses a dedicated private [RandomNumberGenerator] for pitch jitter only). Gracefully
## skips audio playback with zero errors/warnings when `.ogg` stems are not yet on disk while
## still exercising polyphony, cooldown, scheduling, and ducking logic deterministically.

## Hard cap on simultaneous combat [AudioStreamPlayer] voices.
const MAX_VOICES: int = 6
## Default anti-spam cooldown in milliseconds per trigger key (`40–60 ms` target window).
const DEFAULT_COOLDOWN_MS: int = 50
## Minimum recommended anti-spam cooldown in milliseconds.
const MIN_COOLDOWN_MS: int = 40
## Maximum recommended anti-spam cooldown in milliseconds.
const MAX_COOLDOWN_MS: int = 60
## Symmetric micro-pitch jitter fraction (`±3%`).
const PITCH_JITTER_FRAC: float = 0.03
## Default base directory for relative combat stem paths.
const DEFAULT_BASE_DIR: String = "res://assets/audio/sfx"
## Default Tier-3 ultimate music ducking depth at `1×` / `2×` playback speed.
const TIER3_DUCK_DB_NORMAL: float = -9.0
## Lighter Tier-3 ultimate music ducking depth at `4×` playback speed.
const TIER3_DUCK_DB_FAST: float = -2.0
## Default minimum Tier-3 music ducking duration in milliseconds.
const DEFAULT_TIER3_DUCK_MS: int = 1350
## Synthetic logical voice duration (seconds) when a stem file is absent on disk.
const DEFAULT_VIRTUAL_VOICE_SEC: float = 0.25
## Supported audio extensions checked when resolving extensionless stem paths.
const SUPPORTED_EXTENSIONS: Array[String] = [".ogg", ".wav", ".mp3"]

var _recipes: Dictionary = {}
var _audio_manager: AudioManager = null
var _base_dir: String = DEFAULT_BASE_DIR
var _stream_loader: Callable = Callable()
var _rng := RandomNumberGenerator.new()

var _speed_mult: float = 1.0
var _scrubbing: bool = false
var _muted: bool = false
var _cooldown_ms: int = DEFAULT_COOLDOWN_MS
var _clock_sec: float = 0.0
var _voice_seq: int = 0
var _last_duck_db: float = 0.0
var _local_duck_remaining_sec: float = 0.0

var _pool_ready: bool = false
var _voices: Array[Dictionary] = []
var _pending_layers: Array[Dictionary] = []
var _cooldown_until_sec: Dictionary = {}  # trigger_key -> float clock_sec
var _stream_cache: Dictionary = {}  # stem_key -> AudioStream (or null when missing)
var _exists_cache: Dictionary = {}  # stem_key -> bool


func _init() -> void:
	name = "CombatSfxMixer"
	set_process(false)
	_rng.seed = int(Time.get_ticks_usec()) ^ int(OS.get_process_id() * 2246822519)


func _ready() -> void:
	_ensure_pool()
	_update_process_state()


func _process(delta: float) -> void:
	_step_layers_and_voices(delta)
	if _audio_manager != null and not _audio_manager.is_inside_tree():
		_audio_manager.step_music_duck(delta)
		_sync_duck_from_manager()
	elif _audio_manager != null:
		_sync_duck_from_manager()
	else:
		_step_local_duck(delta)
	_update_process_state()


## Configures the mixer from [param recipes] (`sfx_recipes.json`), optional [param audio_manager]
## for Tier-3 music ducking, and [param base_dir] for relative stem resolution.
func configure(
	recipes: Dictionary, audio_manager: AudioManager = null, base_dir: String = DEFAULT_BASE_DIR
) -> void:
	_recipes = recipes.duplicate(true) if not recipes.is_empty() else {}
	_audio_manager = audio_manager
	_base_dir = base_dir.strip_edges() if base_dir.strip_edges() != "" else DEFAULT_BASE_DIR
	clear_stream_cache()
	_ensure_pool()
	_refresh_voice_buses()


## Seeds the private presentation-only jitter [RandomNumberGenerator] for deterministic unit tests.
func set_jitter_seed(seed_value: int) -> void:
	_rng.seed = seed_value


## Sets an optional injectable stream loader callable `func(res_path: String) -> AudioStream`
## for deterministic headless unit testing without on-disk audio assets.
func set_stream_loader(loader: Callable) -> void:
	_stream_loader = loader
	clear_stream_cache()


## Sets the per-key anti-spam cooldown window in milliseconds (default `50 ms`).
func set_cooldown_ms(cooldown_ms: int) -> void:
	_cooldown_ms = clampi(cooldown_ms, 0, 500)


## Sets the combat playback speed multiplier (`1×`, `2×`, `4×`), compressing delayed layer offsets
## and using lighter `-2 dB` Tier-3 music ducking at `4×` speed.
func set_speed(speed_mult: float) -> void:
	if is_nan(speed_mult) or is_inf(speed_mult) or speed_mult <= 0.0:
		_speed_mult = 1.0
	else:
		_speed_mult = clampf(speed_mult, 0.25, 8.0)


## Returns the currently active playback speed multiplier.
func speed_multiplier() -> float:
	return _speed_mult


## Enables or disables timeline scrubbing mode. When `true`, suppresses all new SFX and immediately
## calls [method stop_all] (including restoring any active music ducking).
func set_scrubbing(scrubbing: bool) -> void:
	_scrubbing = scrubbing
	if _scrubbing:
		stop_all()


## Returns true while combat SFX playback is suppressed for timeline scrubbing.
func is_scrubbing() -> bool:
	return _scrubbing


## Mutes or unmutes combat SFX scheduling. Muting immediately stops active and pending voices.
func set_muted(muted: bool) -> void:
	_muted = muted
	if _muted:
		stop_all()


## Returns true when combat SFX playback is muted.
func is_muted() -> bool:
	return _muted


## Resolves the SFX recipe dictionary for [param art_id] with optional [param meta]:
## checks `arts[art_id]` first, then `tal:<template_id>:t<tier>` in `talismans`,
## then Phù Bảo strikes (`meta.hit_kind == "phu_bao"` or `art_id == "phu_bao"` / `"phu_bao_*"`:
## `meta.sealed_art_id` in `arts` -> `talismans["phu_bao_<elem>"]` -> `"phu_bao_t<tier>"` -> `"phu_bao"`),
## direct `talismans[art_id]`, and finally `special[art_id]` (`pb_start`, `pb_interrupt`, `tribulation_strike`).
## Returns `{}` if no authored recipe matches.
func recipe_for(art_id: String, meta: Dictionary = {}) -> Dictionary:
	var clean_id: String = art_id.strip_edges()
	var arts_raw: Variant = _recipes.get("arts", {})
	var arts: Dictionary = arts_raw as Dictionary if arts_raw is Dictionary else {}
	if clean_id != "" and arts.has(clean_id):
		var found: Variant = arts[clean_id]
		if found is Dictionary:
			return found as Dictionary

	var tals_raw: Variant = _recipes.get("talismans", {})
	var tals: Dictionary = tals_raw as Dictionary if tals_raw is Dictionary else {}
	if clean_id.begins_with("tal:"):
		var parts: PackedStringArray = clean_id.split(":")
		if parts.size() >= 2:
			var tpl_id: String = parts[1].strip_edges()
			if tpl_id != "" and tals.has(tpl_id) and tals[tpl_id] is Dictionary:
				return tals[tpl_id] as Dictionary

	var hit_kind: String = str(meta.get("hit_kind", "")).strip_edges().to_lower()
	if hit_kind == "phu_bao" or clean_id == "phu_bao" or clean_id.begins_with("phu_bao_") or clean_id.begins_with("pb:"):
		var sealed_id: String = str(meta.get("sealed_art_id", "")).strip_edges()
		if sealed_id != "" and arts.has(sealed_id) and arts[sealed_id] is Dictionary:
			return arts[sealed_id] as Dictionary
		if clean_id.begins_with("phu_bao_") and tals.has(clean_id) and tals[clean_id] is Dictionary:
			return tals[clean_id] as Dictionary
		var elem_slug: String = _normalize_elem_slug(str(meta.get("element", "")))
		if elem_slug != "":
			var pb_el_key: String = "phu_bao_" + elem_slug
			if tals.has(pb_el_key) and tals[pb_el_key] is Dictionary:
				return tals[pb_el_key] as Dictionary
		var pb_tier: int = int(meta.get("tier", meta.get("tier_override", 0)))
		if pb_tier > 0:
			var pb_t_key: String = "phu_bao_t" + str(pb_tier)
			if tals.has(pb_t_key) and tals[pb_t_key] is Dictionary:
				return tals[pb_t_key] as Dictionary
		if tals.has("phu_bao") and tals["phu_bao"] is Dictionary:
			return tals["phu_bao"] as Dictionary

	if clean_id != "" and tals.has(clean_id) and tals[clean_id] is Dictionary:
		return tals[clean_id] as Dictionary

	var special_raw: Variant = _recipes.get("special", {})
	var special: Dictionary = special_raw as Dictionary if special_raw is Dictionary else {}
	if clean_id != "" and special.has(clean_id) and special[clean_id] is Dictionary:
		return special[clean_id] as Dictionary
	return {}


## Schedules combat SFX for [param art_id] using [method recipe_for] (covering arts, talismans,
## Phù Bảo, and special cues, or a deterministic fallback when absent). Returns a structured
## telemetry dictionary `{played, tier, layers_scheduled, active_voices, duck_db, reason, used_hero_clip}`.
func play_art(art_id: String, meta: Dictionary = {}) -> Dictionary:
	var clean_id: String = art_id.strip_edges()
	if _scrubbing:
		return _telemetry(false, 0, 0, 0.0, "scrubbing", false)
	if _muted:
		return _telemetry(false, 0, 0, 0.0, "muted", false)
	if clean_id == "":
		return _telemetry(false, 0, 0, 0.0, "empty_id", false)
	var recipe: Dictionary = recipe_for(clean_id, meta)
	if recipe.is_empty():
		recipe = _build_fallback_art_recipe(clean_id, meta)
	return _play_art_recipe(clean_id, "art:" + clean_id, recipe, meta)


## Schedules combat SFX for ward [param ward_id] and [param event_kind] (`"raise"`, `"absorb"`,
## or `"shatter"`). Returns a structured telemetry dictionary for deterministic unit tests.
func play_ward_event(ward_id: String, event_kind: String) -> Dictionary:
	var clean_ward: String = ward_id.strip_edges()
	var kind: String = event_kind.strip_edges().to_lower()
	if _scrubbing:
		return _telemetry(false, 0, 0, 0.0, "scrubbing", false)
	if _muted:
		return _telemetry(false, 0, 0, 0.0, "muted", false)
	if kind not in ["raise", "absorb", "shatter"]:
		return _telemetry(false, 0, 0, 0.0, "invalid_event_kind", false)
	var trigger_key: String = "ward:%s:%s" % [clean_ward, kind]
	if _is_on_cooldown(trigger_key):
		return _telemetry(false, 0, 0, 0.0, "cooldown", false)

	_ensure_pool()
	_mark_cooldown(trigger_key)

	var wards_raw: Variant = _recipes.get("wards", {})
	var ward_def: Dictionary = {}
	if wards_raw is Dictionary and (wards_raw as Dictionary).has(clean_ward):
		var raw_entry: Variant = (wards_raw as Dictionary)[clean_ward]
		if raw_entry is Dictionary:
			ward_def = raw_entry as Dictionary

	var stem_key: String = "%s_stem" % kind
	var stem: String = _resolve_material_ward_stem(clean_ward, ward_def, kind)
	if stem == "":
		stem = str(ward_def.get(stem_key, "")).strip_edges()
	if stem == "":
		stem = "combat/ward/%s_shell_phys" % kind
	var base_pitch: float = _safe_pitch(float(ward_def.get("pitch_scale", 1.0)))
	var gain_db: float = _safe_gain_db(float(ward_def.get("gain_db", 0.0)))
	var priority: int = 28 if kind == "shatter" else (15 if kind == "raise" else 13)
	var tier: int = 2 if kind == "shatter" else 1

	var layer_entry: Dictionary = {
		"remaining_sec": 0.0,
		"art_id": clean_ward if clean_ward != "" else "ward",
		"role": kind,
		"stem": stem,
		"pitch_scale": _apply_pitch_jitter(base_pitch),
		"gain_db": gain_db,
		"lowpass_hz": 0.0,
		"priority": priority,
	}
	_fire_layer(layer_entry)
	_update_process_state()
	var out: Dictionary = _telemetry(true, tier, 1, 0.0, "ok", false)
	out["ward_id"] = clean_ward
	out["event_kind"] = kind
	out["stem"] = stem
	return out


## Schedules a dramatic combat cinematography SFX cue (`"t3_clash"`, `"ko_finisher"`, or `"climax_pulse"`)
## from `combat/cinema/`, applying timed music bus ducking for Tier-3 clashes (`-4 dB` / `1.2 s`)
## and KO finishers (`-6 dB` / `1.8 s`). Returns a structured telemetry dictionary.
func play_cinema_cue(cue_name: String) -> Dictionary:
	var key: String = cue_name.strip_edges().to_lower()
	if _scrubbing:
		var t_sc: Dictionary = _telemetry(false, 3, 0, 0.0, "scrubbing", false)
		t_sc["cue_name"] = key
		t_sc["stem"] = ""
		return t_sc
	if _muted:
		var t_mu: Dictionary = _telemetry(false, 3, 0, 0.0, "muted", false)
		t_mu["cue_name"] = key
		t_mu["stem"] = ""
		return t_mu

	var stem: String = ""
	var raw_duck_db: float = 0.0
	var raw_duck_sec: float = 0.0
	var gain_db: float = 0.0
	var tier: int = 3
	match key:
		"t3_clash":
			stem = "combat/cinema/cinema_t3_clash_boom"
			raw_duck_db = -4.0
			raw_duck_sec = 1.2
			gain_db = 0.5
		"ko_finisher":
			stem = "combat/cinema/cinema_ko_finisher_gong"
			raw_duck_db = -6.0
			raw_duck_sec = 1.8
			gain_db = 1.0
		"climax_pulse":
			stem = "combat/cinema/cinema_climax_tension_pulse"
			raw_duck_db = 0.0
			raw_duck_sec = 0.0
			gain_db = -1.0
			tier = 2
		_:
			var t_unk: Dictionary = _telemetry(false, 0, 0, 0.0, "unknown_cue", false)
			t_unk["cue_name"] = key
			t_unk["stem"] = ""
			return t_unk

	var trigger_key: String = "cinema:" + key
	if _is_on_cooldown(trigger_key):
		var t_cd: Dictionary = _telemetry(false, tier, 0, 0.0, "cooldown", false)
		t_cd["cue_name"] = key
		t_cd["stem"] = stem
		return t_cd

	_ensure_pool()
	_mark_cooldown(trigger_key)

	var duck_db: float = 0.0
	if raw_duck_db < 0.0 and raw_duck_sec > 0.0:
		duck_db = clampf(raw_duck_db, AudioBusController.MIN_DUCK_DB, 0.0)
		if _speed_mult >= 3.5:
			duck_db = maxf(duck_db, TIER3_DUCK_DB_FAST)
		_apply_music_duck(duck_db, maxf(0.12, raw_duck_sec / _speed_mult))

	var layer_entry: Dictionary = {
		"remaining_sec": 0.0,
		"art_id": key,
		"role": "hero",
		"stem": stem,
		"pitch_scale": 1.0,
		"gain_db": _safe_gain_db(gain_db),
		"lowpass_hz": 0.0,
		"priority": _layer_priority(tier, "hero"),
	}
	_fire_layer(layer_entry)
	_update_process_state()
	var out: Dictionary = _telemetry(true, tier, 1, duck_db, "ok", true)
	out["cue_name"] = key
	out["stem"] = stem
	return out


## Schedules a signature strike SFX for a Spirit Beast or Spirit Insect Swarm companion using
## `recipes.companions[resolved_key]` (falling back to `"swarm_generic"` or `"beast_generic"`).
## Accepts exact family/species IDs (e.g. `"wolf_hound"`, `"thiet_khai"`), prefixed combat IDs
## (`"beast:..."`, `"colony:..."`), or optional metadata [param comp_info] (`family`, `species`,
## `name`, `tags`, `kind`, `is_swarm`). Returns a structured telemetry dictionary `{played, tier,
## layers_scheduled, active_voices, duck_db, reason, used_hero_clip, companion_id, resolved_key,
## stem, is_swarm}`.
func play_companion_strike(
	companion_id: String, is_swarm: bool = false, comp_info: Dictionary = {}
) -> Dictionary:
	var clean_id: String = companion_id.strip_edges()
	var low_id: String = clean_id.to_lower()
	var c_kind: String = str(comp_info.get("kind", "")).strip_edges().to_lower()
	var effective_swarm: bool = (
		is_swarm
		or bool(comp_info.get("is_swarm", false))
		or c_kind.contains("swarm")
		or c_kind.contains("insect")
		or c_kind.contains("colony")
		or low_id.contains("swarm")
		or low_id.contains("insect")
		or low_id.contains("colony")
	)
	if _scrubbing:
		var t_sc: Dictionary = _telemetry(false, 1, 0, 0.0, "scrubbing", false)
		t_sc["companion_id"] = clean_id
		t_sc["resolved_key"] = ""
		t_sc["stem"] = ""
		t_sc["is_swarm"] = effective_swarm
		return t_sc
	if _muted:
		var t_mu: Dictionary = _telemetry(false, 1, 0, 0.0, "muted", false)
		t_mu["companion_id"] = clean_id
		t_mu["resolved_key"] = ""
		t_mu["stem"] = ""
		t_mu["is_swarm"] = effective_swarm
		return t_mu

	var resolved_key: String = _resolve_companion_key(clean_id, effective_swarm, comp_info)
	var trigger_key: String = "companion:" + (clean_id if clean_id != "" else resolved_key)
	if _is_on_cooldown(trigger_key):
		var t_cd: Dictionary = _telemetry(false, 1, 0, 0.0, "cooldown", false)
		t_cd["companion_id"] = clean_id
		t_cd["resolved_key"] = resolved_key
		t_cd["stem"] = ""
		t_cd["is_swarm"] = effective_swarm
		return t_cd

	_ensure_pool()
	_mark_cooldown(trigger_key)

	var comps_raw: Variant = _recipes.get("companions", {})
	var comp_def: Dictionary = {}
	if comps_raw is Dictionary and (comps_raw as Dictionary).has(resolved_key):
		var raw_entry: Variant = (comps_raw as Dictionary)[resolved_key]
		if raw_entry is Dictionary:
			comp_def = raw_entry as Dictionary

	var stem: String = str(comp_def.get("stem", "")).strip_edges()
	if stem == "":
		stem = "combat/companions/" + resolved_key
	var base_pitch: float = _safe_pitch(float(comp_def.get("pitch_scale", 1.0)))
	var gain_db: float = _safe_gain_db(float(comp_def.get("gain_db", -1.5)))

	var layer_entry: Dictionary = {
		"remaining_sec": 0.0,
		"art_id": clean_id if clean_id != "" else resolved_key,
		"role": "companion",
		"stem": stem,
		"pitch_scale": _apply_pitch_jitter(base_pitch),
		"gain_db": gain_db,
		"lowpass_hz": 0.0,
		"priority": _layer_priority(1, "companion"),
	}
	_fire_layer(layer_entry)
	_update_process_state()
	var out: Dictionary = _telemetry(true, 1, 1, 0.0, "ok", false)
	out["companion_id"] = clean_id
	out["resolved_key"] = resolved_key
	out["stem"] = stem
	out["is_swarm"] = effective_swarm
	return out


## Resolves the companion SFX key for [param companion_id] and optional [param comp_info]
## without scheduling audio (pure query helper for diagnostics and unit tests).
func resolve_companion_key(
	companion_id: String, is_swarm: bool = false, comp_info: Dictionary = {}
) -> String:
	var low_id: String = companion_id.strip_edges().to_lower()
	var c_kind: String = str(comp_info.get("kind", "")).strip_edges().to_lower()
	var effective_swarm: bool = (
		is_swarm
		or bool(comp_info.get("is_swarm", false))
		or c_kind.contains("swarm")
		or c_kind.contains("insect")
		or c_kind.contains("colony")
		or low_id.contains("swarm")
		or low_id.contains("insect")
		or low_id.contains("colony")
	)
	return _resolve_companion_key(companion_id, effective_swarm, comp_info)


## Schedules an audible combat mechanic or Sprint 5 HUD telegraph sting using existing shipped
## combat stems (`cull`, `empower`, `dipper_7`, `cleanse`, `reflect`, `heal`, `belt_pill`,
## `combo_step`, `death_refusal_trigger`, `escape`). Respects the `6`-voice cap, anti-spam
## cooldown, speed compression, mute, and scrub-safety silence. Returns a structured telemetry dictionary.
func play_mechanic_cue(kind: String) -> Dictionary:
	var raw_key: String = kind.strip_edges().to_lower()
	if _scrubbing:
		var t_sc: Dictionary = _telemetry(false, 0, 0, 0.0, "scrubbing", false)
		t_sc["kind"] = raw_key
		t_sc["stem"] = ""
		return t_sc
	if _muted:
		var t_mu: Dictionary = _telemetry(false, 0, 0, 0.0, "muted", false)
		t_mu["kind"] = raw_key
		t_mu["stem"] = ""
		return t_mu

	var canon_key: String = raw_key
	var stem: String = ""
	var base_pitch: float = 1.0
	var gain_db: float = -3.0
	var raw_duck_db: float = 0.0
	var raw_duck_sec: float = 0.0
	var tier: int = 1
	var role: String = "resonance"

	match raw_key:
		"cull":
			canon_key = "cull"
			stem = "combat/resonance/thunder_roll"
			base_pitch = 0.94
			gain_db = -1.0
			raw_duck_db = -3.0
			raw_duck_sec = 0.45
			tier = 2
			role = "impact"
		"empower":
			canon_key = "empower"
			stem = "combat/cast/qi_channel"
			base_pitch = 1.25
			gain_db = -4.0
			tier = 1
			role = "resonance"
		"dipper_7", "dipper":
			canon_key = "dipper_7"
			stem = "combat/resonance/jade_chime"
			base_pitch = 1.22
			gain_db = -3.0
			tier = 2
			role = "resonance"
		"cleanse":
			canon_key = "cleanse"
			stem = "combat/impact/prism_chime"
			base_pitch = 1.30
			gain_db = -4.0
			tier = 1
			role = "resonance"
		"reflect", "return":
			canon_key = "reflect"
			stem = "combat/cinema/ward_raise_sword_ring"
			base_pitch = 1.18
			gain_db = -3.0
			tier = 1
			role = "impact"
		"heal":
			canon_key = "heal"
			stem = "combat/elem/water_surge"
			base_pitch = 1.16
			gain_db = -5.0
			tier = 1
			role = "elem"
		"belt_pill", "combat_belt_pill":
			canon_key = "belt_pill"
			stem = "craft_pill/craft_pill"
			base_pitch = 1.08
			gain_db = -2.0
			tier = 1
			role = "resonance"
		"combo_step", "combo", "step":
			canon_key = "combo_step"
			stem = "combat/elem/metal_shing"
			base_pitch = 1.12
			gain_db = -5.5
			tier = 0
			role = "cast"
		"death_refusal_trigger", "death_refusal":
			canon_key = "death_refusal_trigger"
			stem = "combat/cinema/ward_shatter_bell"
			base_pitch = 0.96
			gain_db = 0.0
			raw_duck_db = -3.5
			raw_duck_sec = 0.65
			tier = 2
			role = "shatter"
		"escape":
			canon_key = "escape"
			stem = "combat/elem/wind_gust"
			base_pitch = 1.18
			gain_db = -4.5
			tier = 1
			role = "elem"
		_:
			var t_unk: Dictionary = _telemetry(false, 0, 0, 0.0, "unknown_cue", false)
			t_unk["kind"] = raw_key
			t_unk["stem"] = ""
			return t_unk

	var trigger_key: String = "mech:" + canon_key
	if _is_on_cooldown(trigger_key):
		var t_cd: Dictionary = _telemetry(false, tier, 0, 0.0, "cooldown", false)
		t_cd["kind"] = canon_key
		t_cd["stem"] = stem
		return t_cd

	_ensure_pool()
	_mark_cooldown(trigger_key)

	var duck_db: float = 0.0
	if raw_duck_db < 0.0 and raw_duck_sec > 0.0:
		duck_db = clampf(raw_duck_db, AudioBusController.MIN_DUCK_DB, 0.0)
		if _speed_mult >= 3.5:
			duck_db = maxf(duck_db, TIER3_DUCK_DB_FAST)
		_apply_music_duck(duck_db, maxf(0.12, raw_duck_sec / _speed_mult))

	var final_pitch: float = _apply_pitch_jitter(_safe_pitch(base_pitch))
	var final_gain: float = _safe_gain_db(gain_db)
	var layer_entry: Dictionary = {
		"remaining_sec": 0.0,
		"art_id": canon_key,
		"role": role,
		"stem": stem,
		"pitch_scale": final_pitch,
		"gain_db": final_gain,
		"lowpass_hz": 0.0,
		"priority": _layer_priority(tier, role),
	}
	_fire_layer(layer_entry)
	_update_process_state()
	var out: Dictionary = _telemetry(true, tier, 1, duck_db, "ok", false)
	out["kind"] = canon_key
	out["stem"] = stem
	out["pitch_scale"] = final_pitch
	out["gain_db"] = final_gain
	return out


## Plays a Heavenly Tribulation boss's bespoke signature calamity SFX cue.
func play_tribulation_boss_cue(boss_id: String, pitch_jitter: bool = true) -> Dictionary:
	var clean_id: String = boss_id.strip_edges()
	if _scrubbing:
		return _telemetry(false, 3, 0, 0.0, "scrubbing", false)
	if _muted:
		return _telemetry(false, 3, 0, 0.0, "muted", false)
	if clean_id == "":
		return _telemetry(false, 3, 0, 0.0, "empty_id", false)
	var trigger_key: String = "trib_boss:" + clean_id
	if _is_on_cooldown(trigger_key):
		return _telemetry(false, 3, 0, 0.0, "cooldown", false)

	_ensure_pool()
	_mark_cooldown(trigger_key)

	var bosses_raw: Variant = _recipes.get("tribulation_bosses", {})
	var boss_def: Dictionary = {}
	if bosses_raw is Dictionary and (bosses_raw as Dictionary).has(clean_id):
		var raw_b: Variant = (bosses_raw as Dictionary)[clean_id]
		if raw_b is Dictionary:
			boss_def = raw_b as Dictionary

	var stem: String = str(boss_def.get("stem", boss_def.get("hero_clip", ""))).strip_edges()
	if stem == "" and boss_def.get("layers") is Array:
		var blayers: Array = boss_def["layers"] as Array
		if not blayers.is_empty() and blayers[0] is Dictionary:
			stem = str((blayers[0] as Dictionary).get("stem", "")).strip_edges()
	if stem == "":
		var boss_cand: String = "combat/tribulation/boss_" + clean_id
		stem = boss_cand if _stem_exists(boss_cand) else "combat/hero/tribulation_strike"

	var base_pitch: float = _safe_pitch(float(boss_def.get("pitch_scale", 1.0)))
	var final_pitch: float = _apply_pitch_jitter(base_pitch) if pitch_jitter else base_pitch
	var gain_db: float = _safe_gain_db(float(boss_def.get("gain_db", 0.0)))
	var raw_duck_db: float = float(boss_def.get("music_duck_db", -4.5))
	var duck_db: float = 0.0
	if raw_duck_db < 0.0:
		duck_db = clampf(raw_duck_db, AudioBusController.MIN_DUCK_DB, 0.0)
		if _speed_mult >= 3.5:
			duck_db = maxf(duck_db, TIER3_DUCK_DB_FAST)
		var duck_ms: int = maxi(200, int(boss_def.get("music_duck_ms", 1100)))
		_apply_music_duck(duck_db, maxf(0.12, (float(duck_ms) / 1000.0) / _speed_mult))

	var layer_entry: Dictionary = {
		"remaining_sec": 0.0,
		"art_id": clean_id,
		"role": "hero",
		"stem": stem,
		"pitch_scale": final_pitch,
		"gain_db": gain_db,
		"lowpass_hz": 0.0,
		"priority": _layer_priority(3, "hero"),
	}
	_fire_layer(layer_entry)
	_update_process_state()
	var out: Dictionary = _telemetry(true, 3, 1, duck_db, "ok", true)
	out["boss_id"] = clean_id
	out["stem"] = stem
	return out


## Plays a Heavenly Tribulation lifecycle cue (trib_phase2_manifest, trib_wave_reveal, trib_cloud_strike_impact, trib_survived_ascend, trib_death_fall).
func play_tribulation_transition(cue_id: String) -> Dictionary:
	var clean_raw: String = cue_id.strip_edges()
	if _scrubbing:
		return _telemetry(false, 2, 0, 0.0, "scrubbing", false)
	if _muted:
		return _telemetry(false, 2, 0, 0.0, "muted", false)
	if clean_raw == "":
		return _telemetry(false, 2, 0, 0.0, "empty_id", false)

	var cue_key: String = clean_raw.get_file().get_basename()
	if cue_key == "":
		cue_key = clean_raw
	var trigger_key: String = "trib_transition:" + cue_key
	if _is_on_cooldown(trigger_key):
		return _telemetry(false, 2, 0, 0.0, "cooldown", false)

	var special_raw: Variant = _recipes.get("special", {})
	var rec: Dictionary = {}
	if special_raw is Dictionary and (special_raw as Dictionary).has(cue_key):
		var raw_e: Variant = (special_raw as Dictionary)[cue_key]
		if raw_e is Dictionary:
			rec = (raw_e as Dictionary).duplicate(true)

	var default_duck_db: float = (
		-5.5
		if cue_key == "trib_phase2_manifest"
		else (-3.5 if cue_key in ["trib_survived_ascend", "trib_death_fall"] else 0.0)
	)
	var default_duck_ms: int = 1350 if cue_key == "trib_phase2_manifest" else 900

	if not rec.is_empty() and (rec.has("layers") or str(rec.get("hero_clip", "")).strip_edges() != ""):
		if cue_key == "trib_phase2_manifest":
			var r_duck: float = float(rec.get("music_duck_db", default_duck_db))
			rec["music_duck_db"] = minf(r_duck, -5.5) if r_duck < 0.0 else -5.5
			rec["music_duck_ms"] = maxi(int(rec.get("music_duck_ms", default_duck_ms)), default_duck_ms)
		var res: Dictionary = _play_art_recipe(cue_key, trigger_key, rec, {"tier": int(rec.get("tier", 2)), "element": "thunder"})
		res["cue_id"] = cue_key
		return res

	_ensure_pool()
	_mark_cooldown(trigger_key)

	var stem: String = str(rec.get("stem", "")).strip_edges()
	if stem == "":
		stem = clean_raw if clean_raw.contains("/") else ("combat/tribulation/" + cue_key)
	var base_pitch: float = _safe_pitch(float(rec.get("pitch_scale", 1.0)))
	var gain_db: float = _safe_gain_db(float(rec.get("gain_db", 0.0)))
	var raw_duck: float = float(rec.get("music_duck_db", default_duck_db))
	var duck_db: float = 0.0
	if raw_duck < 0.0:
		duck_db = clampf(raw_duck, AudioBusController.MIN_DUCK_DB, 0.0)
		if _speed_mult >= 3.5:
			duck_db = maxf(duck_db, TIER3_DUCK_DB_FAST)
		var duck_ms: int = maxi(200, int(rec.get("music_duck_ms", default_duck_ms)))
		_apply_music_duck(duck_db, maxf(0.12, (float(duck_ms) / 1000.0) / _speed_mult))

	var eff_tier: int = 3 if cue_key == "trib_phase2_manifest" else 2
	var layer_entry: Dictionary = {
		"remaining_sec": 0.0,
		"art_id": cue_key,
		"role": "hero",
		"stem": stem,
		"pitch_scale": base_pitch,
		"gain_db": gain_db,
		"lowpass_hz": 0.0,
		"priority": _layer_priority(eff_tier, "hero"),
	}
	_fire_layer(layer_entry)
	_update_process_state()
	var out: Dictionary = _telemetry(true, eff_tier, 1, duck_db, "ok", true)
	out["cue_id"] = cue_key
	out["stem"] = stem
	return out


## Schedules the Heavenly Tribulation lightning strike recipe (`recipes.special.tribulation_strike`
## or a Tier-3 lightning fallback) with Tier-3 music ducking. When [param boss_id] is provided,
## cleanly layers `trib_cloud_strike_impact` with the boss's bespoke `boss_<boss_id>` cue.
func play_tribulation_strike(boss_id: String = "") -> Dictionary:
	if _scrubbing:
		return _telemetry(false, 0, 0, 0.0, "scrubbing", false)
	if _muted:
		return _telemetry(false, 0, 0, 0.0, "muted", false)
	var clean_boss: String = boss_id.strip_edges()
	if clean_boss != "":
		var impact_stem: String = "combat/tribulation/trib_cloud_strike_impact"
		var boss_stem: String = ""
		var bosses_raw: Variant = _recipes.get("tribulation_bosses", {})
		if bosses_raw is Dictionary and (bosses_raw as Dictionary).has(clean_boss):
			var bd_v: Variant = (bosses_raw as Dictionary)[clean_boss]
			if bd_v is Dictionary:
				boss_stem = str((bd_v as Dictionary).get("stem", (bd_v as Dictionary).get("hero_clip", ""))).strip_edges()
		if boss_stem == "":
			boss_stem = "combat/tribulation/boss_" + clean_boss
		if _stem_exists(impact_stem) or _stem_exists(boss_stem):
			var boss_layers: Array[Dictionary] = []
			if _stem_exists(impact_stem):
				boss_layers.append(
					{
						"role": "impact",
						"stem": impact_stem,
						"delay_ms": 0,
						"pitch_scale": 1.0,
						"gain_db": 0.0,
						"lowpass_hz": 0.0,
					}
				)
			if _stem_exists(boss_stem):
				boss_layers.append(
					{
						"role": "hero",
						"stem": boss_stem,
						"delay_ms": 75 if not boss_layers.is_empty() else 0,
						"pitch_scale": 1.0,
						"gain_db": 0.5,
						"lowpass_hz": 0.0,
					}
				)
			var layered_recipe: Dictionary = {
				"tier": 3,
				"element": "lightning",
				"hero_clip": "",
				"music_duck_db": -5.0,
				"music_duck_ms": 1150,
				"layers": boss_layers,
			}
			var res_b: Dictionary = _play_art_recipe(
				"tribulation_strike", "special:tribulation_strike", layered_recipe, {"tier": 3, "element": "lightning"}
			)
			res_b["boss_id"] = clean_boss
			return res_b

	var special_raw: Variant = _recipes.get("special", {})
	var recipe: Dictionary = {}
	if special_raw is Dictionary and (special_raw as Dictionary).has("tribulation_strike"):
		var raw_entry: Variant = (special_raw as Dictionary)["tribulation_strike"]
		if raw_entry is Dictionary:
			recipe = raw_entry as Dictionary
	if recipe.is_empty():
		recipe = _build_fallback_tribulation_recipe()
	return _play_art_recipe(
		"tribulation_strike", "special:tribulation_strike", recipe, {"tier": 3, "element": "lightning"}
	)


## Schedules the Phù Bảo channeling start SFX (`recipes.special.pb_start` or a deterministic
## talisman-snap + qi-channel fallback). Returns a structured telemetry dictionary.
func play_pb_start(art_id: String = "") -> Dictionary:
	if _scrubbing:
		return _telemetry(false, 0, 0, 0.0, "scrubbing", false)
	if _muted:
		return _telemetry(false, 0, 0, 0.0, "muted", false)
	var recipe: Dictionary = recipe_for("pb_start")
	if recipe.is_empty():
		recipe = _build_fallback_art_recipe("pb_start", {"tier": 2, "element": "chaos"})
	var clean_id: String = art_id.strip_edges()
	var eff_id: String = clean_id if clean_id != "" else "pb_start"
	return _play_art_recipe(eff_id, "special:pb_start", recipe, {"tier": 2, "element": "chaos"})


## Schedules the Phù Bảo channel-interrupt recoil SFX (`recipes.special.pb_interrupt` or a
## deterministic metal shatter fallback). Returns a structured telemetry dictionary.
func play_pb_interrupt(art_id: String = "") -> Dictionary:
	if _scrubbing:
		return _telemetry(false, 0, 0, 0.0, "scrubbing", false)
	if _muted:
		return _telemetry(false, 0, 0, 0.0, "muted", false)
	var recipe: Dictionary = recipe_for("pb_interrupt")
	if recipe.is_empty():
		recipe = _build_fallback_art_recipe("pb_interrupt", {"tier": 2, "element": "metal"})
	var clean_id: String = art_id.strip_edges()
	var eff_id: String = clean_id if clean_id != "" else "pb_interrupt"
	return _play_art_recipe(eff_id, "special:pb_interrupt", recipe, {"tier": 2, "element": "metal"})


## Deterministically advances delayed layer queues, active voice lifetimes, cooldown timers, and
## music duck restoration by [param delta] seconds. Directly callable in headless unit tests.
func step_audio(delta: float) -> void:
	if is_nan(delta) or is_inf(delta) or delta <= 0.0:
		return
	_step_layers_and_voices(delta)
	if _audio_manager != null:
		_audio_manager.step_music_duck(delta)
		_sync_duck_from_manager()
	else:
		_step_local_duck(delta)
	_update_process_state()


## Immediately stops all active combat voices, clears all pending delayed layers and cooldowns,
## and restores music bus ducking (scrub-safety contract).
func stop_all() -> void:
	for v in _voices:
		var p: AudioStreamPlayer = v["player"] as AudioStreamPlayer
		if p != null and p.playing:
			p.stop()
		v["active"] = false
		v["remaining_sec"] = 0.0
	_pending_layers.clear()
	_cooldown_until_sec.clear()
	_last_duck_db = 0.0
	_local_duck_remaining_sec = 0.0
	if _audio_manager != null:
		_audio_manager.restore_music_duck()
	set_process(false)


## Returns the number of currently active combat voices (guaranteed `<= MAX_VOICES`).
func active_voice_count() -> int:
	var count: int = 0
	for v in _voices:
		if bool(v["active"]):
			count += 1
	return count


## Returns the number of delayed layers currently queued for future playback.
func pending_layer_count() -> int:
	return _pending_layers.size()


## Returns the most recent active music ducking offset in decibels (`<= 0.0`, `0.0` once restored).
func last_duck_db() -> float:
	return _last_duck_db


## Clears cached [AudioStream] instances and stem-existence probes.
func clear_stream_cache() -> void:
	_stream_cache.clear()
	_exists_cache.clear()


func _play_art_recipe(art_id: String, trigger_key: String, recipe: Dictionary, meta: Dictionary) -> Dictionary:
	if _is_on_cooldown(trigger_key):
		return _telemetry(false, int(recipe.get("tier", meta.get("tier", 0))), 0, 0.0, "cooldown", false)

	_ensure_pool()
	_mark_cooldown(trigger_key)

	var tier: int = clampi(int(recipe.get("tier", meta.get("tier", 0))), 0, 3)
	var used_hero: bool = false
	var scheduled_layers: Array[Dictionary] = []

	var hero_clip: String = str(recipe.get("hero_clip", "")).strip_edges()
	if tier >= 2 and hero_clip != "" and _stem_exists(hero_clip):
		used_hero = true
		scheduled_layers.append(
			{
				"role": "hero",
				"stem": hero_clip,
				"delay_ms": 0,
				"pitch_scale": 1.0,
				"gain_db": float(recipe.get("hero_gain_db", 0.0)),
				"lowpass_hz": 0.0,
			}
		)
	else:
		var raw_layers: Variant = recipe.get("layers", [])
		if raw_layers is Array:
			for item in raw_layers as Array:
				if item is Dictionary:
					scheduled_layers.append(item as Dictionary)
		if scheduled_layers.is_empty():
			var fb: Dictionary = _build_fallback_art_recipe(art_id, meta)
			for item in fb.get("layers", []) as Array:
				if item is Dictionary:
					scheduled_layers.append(item as Dictionary)

	# Grandiose Tier-3 Audio Swell: layer a subtle deep low-pitched charge resonance swell
	# (`combat/cast/qi_channel` or `combat/cast/bell_charge` at 0.72x pitch, -6.5 dB, 0 ms delay)
	# whenever available on disk so ultimates carry monumental Dao resonance.
	if tier >= 3:
		var el_slug: String = _normalize_elem_slug(str(recipe.get("element", meta.get("element", ""))))
		var prefer_bell: bool = el_slug in ["metal", "earth", "thunder", "light", "phys"]
		var primary_swell: String = "combat/cast/bell_charge" if prefer_bell else "combat/cast/qi_channel"
		var fallback_swell: String = "combat/cast/qi_channel" if prefer_bell else "combat/cast/bell_charge"
		var swell_stem: String = ""
		if _stem_exists(primary_swell):
			swell_stem = primary_swell
		elif _stem_exists(fallback_swell):
			swell_stem = fallback_swell
		if swell_stem != "":
			scheduled_layers.append(
				{
					"role": "resonance",
					"stem": swell_stem,
					"delay_ms": 0,
					"pitch_scale": 0.72,
					"gain_db": -6.5,
					"lowpass_hz": 0.0,
				}
			)

	var duck_db: float = _compute_duck_db(tier, recipe)
	var duck_sec: float = _compute_duck_sec(tier, recipe)
	if duck_db < 0.0 and duck_sec > 0.0:
		_apply_music_duck(duck_db, duck_sec)

	var layers_count: int = 0
	for ldict in scheduled_layers:
		var stem: String = str(ldict.get("stem", "")).strip_edges()
		if stem == "":
			continue
		var role: String = str(ldict.get("role", "impact")).strip_edges().to_lower()
		var delay_ms: int = maxi(0, int(ldict.get("delay_ms", 0)))
		var delay_sec: float = (float(delay_ms) / 1000.0) / _speed_mult
		var base_pitch: float = _safe_pitch(float(ldict.get("pitch_scale", 1.0)))
		var final_pitch: float = _apply_pitch_jitter(base_pitch)
		var gain_db: float = _safe_gain_db(float(ldict.get("gain_db", 0.0)))
		var lowpass_hz: float = maxf(0.0, float(ldict.get("lowpass_hz", 0.0)))
		var priority: int = _layer_priority(tier, role)
		var entry: Dictionary = {
			"remaining_sec": delay_sec,
			"art_id": art_id,
			"role": role,
			"stem": stem,
			"pitch_scale": final_pitch,
			"gain_db": gain_db,
			"lowpass_hz": lowpass_hz,
			"priority": priority,
		}
		layers_count += 1
		if delay_sec <= 0.0:
			_fire_layer(entry)
		else:
			_pending_layers.append(entry)

	_update_process_state()
	return _telemetry(true, tier, layers_count, duck_db, "ok", used_hero)


func _compute_duck_db(tier: int, recipe: Dictionary) -> float:
	var raw_duck: float = float(recipe.get("music_duck_db", TIER3_DUCK_DB_NORMAL if tier >= 3 else 0.0))
	if is_nan(raw_duck) or is_inf(raw_duck):
		raw_duck = TIER3_DUCK_DB_NORMAL if tier >= 3 else 0.0
	if tier >= 3:
		raw_duck = minf(raw_duck, TIER3_DUCK_DB_NORMAL) if raw_duck < 0.0 else TIER3_DUCK_DB_NORMAL
	if raw_duck >= 0.0:
		return 0.0
	var clamped: float = clampf(raw_duck, AudioBusController.MIN_DUCK_DB, 0.0)
	if _speed_mult >= 3.5:
		return maxf(clamped, TIER3_DUCK_DB_FAST)
	return clamped


func _compute_duck_sec(tier: int, recipe: Dictionary) -> float:
	var raw_ms: int = int(recipe.get("music_duck_ms", DEFAULT_TIER3_DUCK_MS))
	if raw_ms <= 0:
		raw_ms = DEFAULT_TIER3_DUCK_MS
	if tier >= 3:
		raw_ms = maxi(raw_ms, DEFAULT_TIER3_DUCK_MS)
	return maxf(0.12, (float(raw_ms) / 1000.0) / _speed_mult)


func _apply_music_duck(duck_db: float, duck_sec: float) -> void:
	_last_duck_db = duck_db
	_local_duck_remaining_sec = maxf(_local_duck_remaining_sec, duck_sec)
	if _audio_manager != null:
		_audio_manager.duck_music(duck_db, duck_sec)
		_last_duck_db = _audio_manager.current_music_duck_db()


func _sync_duck_from_manager() -> void:
	if _audio_manager == null:
		return
	var cur: float = _audio_manager.current_music_duck_db()
	_last_duck_db = cur if cur < -0.0001 else 0.0


func _step_local_duck(delta: float) -> void:
	if _local_duck_remaining_sec <= 0.0:
		return
	_local_duck_remaining_sec = maxf(0.0, _local_duck_remaining_sec - delta)
	if _local_duck_remaining_sec <= 0.0:
		_last_duck_db = 0.0


func _step_layers_and_voices(delta: float) -> void:
	if delta <= 0.0:
		return
	_clock_sec += delta
	for v in _voices:
		if not bool(v["active"]):
			continue
		var rem: float = float(v["remaining_sec"]) - delta
		if rem <= 0.0:
			var p: AudioStreamPlayer = v["player"] as AudioStreamPlayer
			if p != null and p.playing:
				p.stop()
			v["active"] = false
			v["remaining_sec"] = 0.0
		else:
			v["remaining_sec"] = rem

	if not _pending_layers.is_empty():
		var remaining_queue: Array[Dictionary] = []
		var due: Array[Dictionary] = []
		for item in _pending_layers:
			var rem_l: float = float(item["remaining_sec"]) - delta
			if rem_l <= 0.000001:
				due.append(item)
			else:
				item["remaining_sec"] = rem_l
				remaining_queue.append(item)
		_pending_layers = remaining_queue
		for item in due:
			_fire_layer(item)

	if not _cooldown_until_sec.is_empty():
		var expired: Array[String] = []
		for k in _cooldown_until_sec:
			if _clock_sec >= float(_cooldown_until_sec[k]):
				expired.append(str(k))
		for k in expired:
			_cooldown_until_sec.erase(k)


func _fire_layer(entry: Dictionary) -> void:
	_ensure_pool()
	var priority: int = int(entry.get("priority", 0))
	var slot_idx: int = _acquire_voice_slot(priority)
	if slot_idx < 0:
		return
	var v: Dictionary = _voices[slot_idx]
	var p: AudioStreamPlayer = v["player"] as AudioStreamPlayer
	if p != null and p.playing:
		p.stop()

	var stem: String = str(entry.get("stem", ""))
	var pitch_scale: float = _safe_pitch(float(entry.get("pitch_scale", 1.0)))
	var gain_db: float = _safe_gain_db(float(entry.get("gain_db", 0.0)))
	var stream: AudioStream = _load_stream(stem)

	_voice_seq += 1
	var duration_sec: float = DEFAULT_VIRTUAL_VOICE_SEC
	if stream != null:
		var stream_len: float = stream.get_length()
		if stream_len > 0.0:
			duration_sec = maxf(0.05, stream_len / pitch_scale)
		if p != null:
			p.bus = _voice_bus_name()
			p.stream = stream
			p.volume_db = gain_db
			p.pitch_scale = pitch_scale
			if is_inside_tree():
				p.play()

	v["active"] = true
	v["remaining_sec"] = duration_sec
	v["priority"] = priority
	v["started_seq"] = _voice_seq
	v["art_id"] = str(entry.get("art_id", ""))
	v["role"] = str(entry.get("role", ""))
	v["stem"] = stem
	v["pitch_scale"] = pitch_scale
	v["gain_db"] = gain_db
	v["lowpass_hz"] = float(entry.get("lowpass_hz", 0.0))


func _acquire_voice_slot(incoming_priority: int) -> int:
	for i in _voices.size():
		if not bool(_voices[i]["active"]):
			return i
	var victim_idx: int = -1
	var lowest_prio: int = 2147483647
	var oldest_seq: int = 2147483647
	for i in _voices.size():
		var v: Dictionary = _voices[i]
		var prio: int = int(v["priority"])
		var seq: int = int(v["started_seq"])
		if prio < lowest_prio or (prio == lowest_prio and seq < oldest_seq):
			lowest_prio = prio
			oldest_seq = seq
			victim_idx = i
	if victim_idx < 0 or incoming_priority < lowest_prio:
		return -1
	return victim_idx


func _ensure_pool() -> void:
	if _pool_ready:
		return
	var bus_name: StringName = _voice_bus_name()
	for i in MAX_VOICES:
		var p := AudioStreamPlayer.new()
		p.name = "CombatVoice_%d" % i
		p.bus = bus_name
		p.finished.connect(_on_voice_finished.bind(i))
		add_child(p)
		_voices.append(
			{
				"player": p,
				"active": false,
				"remaining_sec": 0.0,
				"priority": 0,
				"started_seq": 0,
				"art_id": "",
				"role": "",
				"stem": "",
				"pitch_scale": 1.0,
				"gain_db": 0.0,
				"lowpass_hz": 0.0,
			}
		)
	_pool_ready = true


func _refresh_voice_buses() -> void:
	var bus_name: StringName = _voice_bus_name()
	for v in _voices:
		var p: AudioStreamPlayer = v["player"] as AudioStreamPlayer
		if p != null:
			p.bus = bus_name


func _voice_bus_name() -> StringName:
	return &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"


func _on_voice_finished(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= _voices.size():
		return
	_voices[slot_idx]["active"] = false
	_voices[slot_idx]["remaining_sec"] = 0.0
	_update_process_state()


func _is_on_cooldown(trigger_key: String) -> bool:
	if _cooldown_ms <= 0 or not _cooldown_until_sec.has(trigger_key):
		return false
	return _clock_sec < float(_cooldown_until_sec[trigger_key])


func _mark_cooldown(trigger_key: String) -> void:
	if _cooldown_ms <= 0:
		return
	_cooldown_until_sec[trigger_key] = _clock_sec + (float(_cooldown_ms) / 1000.0)


func _candidate_paths(stem: String) -> PackedStringArray:
	var out := PackedStringArray()
	var clean: String = stem.strip_edges()
	if clean == "":
		return out
	var base_path: String = clean
	if not clean.begins_with("res://") and not clean.begins_with("user://"):
		var rel: String = clean.substr(1) if clean.begins_with("/") else clean
		base_path = _base_dir.path_join(rel)
	var low: String = base_path.to_lower()
	for ext in SUPPORTED_EXTENSIONS:
		if low.ends_with(ext):
			out.append(base_path)
			return out
	for ext in SUPPORTED_EXTENSIONS:
		out.append(base_path + ext)
	return out


func _stem_exists(stem: String) -> bool:
	var clean: String = stem.strip_edges()
	if clean == "":
		return false
	if _exists_cache.has(clean):
		return bool(_exists_cache[clean])
	var exists: bool = false
	if _stream_loader.is_valid():
		exists = _load_stream(clean) != null
	else:
		for cand in _candidate_paths(clean):
			if ResourceLoader.exists(cand) or FileAccess.file_exists(cand):
				exists = true
				break
	_exists_cache[clean] = exists
	return exists


func _load_stream(stem: String) -> AudioStream:
	var clean: String = stem.strip_edges()
	if clean == "":
		return null
	if _stream_cache.has(clean):
		return _stream_cache[clean] as AudioStream
	var stream: AudioStream = null
	for cand in _candidate_paths(clean):
		if _stream_loader.is_valid():
			var loaded: Variant = _stream_loader.call(cand)
			if loaded is AudioStream:
				stream = loaded as AudioStream
				break
		elif ResourceLoader.exists(cand):
			var res: Resource = ResourceLoader.load(cand)
			if res is AudioStream:
				stream = res as AudioStream
				break
	_stream_cache[clean] = stream
	_exists_cache[clean] = stream != null or bool(_exists_cache.get(clean, false))
	return stream


func _apply_pitch_jitter(base_pitch: float) -> float:
	var jitter: float = _rng.randf_range(-PITCH_JITTER_FRAC, PITCH_JITTER_FRAC)
	return clampf(base_pitch * (1.0 + jitter), 0.25, 4.0)


func _update_process_state() -> void:
	if not is_inside_tree():
		set_process(false)
		return
	var needs_tick: bool = (
		active_voice_count() > 0
		or not _pending_layers.is_empty()
		or not _cooldown_until_sec.is_empty()
		or _local_duck_remaining_sec > 0.0
	)
	set_process(needs_tick)


func _telemetry(
	played: bool, tier: int, layers_scheduled: int, duck_db: float, reason: String, used_hero_clip: bool
) -> Dictionary:
	return {
		"played": played,
		"tier": tier,
		"layers_scheduled": layers_scheduled,
		"active_voices": active_voice_count(),
		"duck_db": duck_db,
		"reason": reason,
		"used_hero_clip": used_hero_clip,
	}


func _resolve_material_ward_stem(ward_id: String, ward_def: Dictionary, kind: String) -> String:
	if kind != "raise" and kind != "shatter":
		return ""
	var low: String = ward_id.strip_edges().to_lower()
	var style: String = str(ward_def.get("style", "")).strip_edges().to_lower()
	var elem: String = str(ward_def.get("element", "")).strip_edges().to_lower()
	var rstem: String = str(ward_def.get("raise_stem", "")).strip_edges().to_lower()
	var cand: String = ""
	if (
		style == "brass_bell"
		or low.contains("bell")
		or low.contains("toll")
		or low.contains("peal")
		or low.contains("gong")
		or rstem.contains("bell")
	):
		cand = "combat/cinema/ward_raise_bell" if kind == "raise" else "combat/cinema/ward_shatter_bell"
	elif style in ["sword", "blade"] or low.contains("sword") or low.contains("blade"):
		cand = "combat/cinema/ward_raise_sword_ring" if kind == "raise" else "combat/cinema/ward_shatter_crystal"
	elif (
		style in ["frost_aegis", "jade_lotus"]
		or elem in ["ice", "cold", "water"]
		or low.contains("frost")
		or low.contains("ice")
		or low.contains("glacier")
		or low.contains("jade")
		or low.contains("crystal")
		or low.contains("lotus")
	):
		cand = "combat/cinema/ward_raise_frost" if kind == "raise" else "combat/cinema/ward_shatter_crystal"
	elif (
		style in ["talisman", "vajra"]
		or low.begins_with("tal:")
		or low.contains("tal_ward")
		or low.contains("talisman")
		or low.contains("vajra")
		or low.contains("kim_cuong")
		or low.contains("seal")
		or low.contains("bulwark")
		or low.contains("golden light")
	):
		cand = "combat/cinema/ward_raise_talisman" if kind == "raise" else "combat/cinema/ward_shatter_seal"
	if cand != "" and _stem_exists(cand):
		return cand
	return ""


static func _normalize_elem_slug(raw: String) -> String:
	var el: String = raw.strip_edges().to_lower()
	match el:
		"hoa", "fire":
			return "fire"
		"moc", "wood":
			return "wood"
		"thuy", "water":
			return "water"
		"tho", "earth":
			return "earth"
		"kim", "metal":
			return "metal"
		"bang", "cold", "ice":
			return "ice"
		"phong", "wind":
			return "wind"
		"loi", "lightning", "thunder":
			return "thunder"
		"hon_don", "chaos":
			return "chaos"
		"soul":
			return "soul"
		"phys", "physical":
			return "phys"
		_:
			return el


static func _safe_pitch(val: float) -> float:
	if is_nan(val) or is_inf(val) or val <= 0.0:
		return 1.0
	return clampf(val, 0.25, 4.0)


static func _safe_gain_db(val: float) -> float:
	if is_nan(val) or is_inf(val):
		return 0.0
	return clampf(val, AudioBusController.MIN_DB, 6.0)


func _resolve_companion_key(
	companion_id: String, is_swarm: bool, comp_info: Dictionary = {}
) -> String:
	var comps_raw: Variant = _recipes.get("companions", {})
	var comps: Dictionary = comps_raw as Dictionary if comps_raw is Dictionary else {}
	var clean: String = companion_id.strip_edges()
	var low: String = clean.to_lower()
	if clean != "" and comps.has(clean):
		return clean
	if low != "" and comps.has(low):
		return low

	var stripped: String = low
	for prefix in ["beast:", "colony:", "swarm:", "companion:"]:
		if stripped.begins_with(prefix):
			stripped = stripped.substr(prefix.length()).strip_edges()
			break
	if stripped != "" and comps.has(stripped):
		return stripped

	var species_raw: String = str(comp_info.get("species", "")).strip_edges().to_lower()
	var family_raw: String = str(comp_info.get("family", "")).strip_edges().to_lower()
	var name_raw: String = str(comp_info.get("name", "")).strip_edges().to_lower()
	if species_raw != "" and comps.has(species_raw):
		return species_raw

	var tag_tokens: Array[String] = []
	var tags_v: Variant = comp_info.get("tags", [])
	if tags_v is Array:
		for tg in tags_v as Array:
			var tgs: String = str(tg).strip_edges().to_lower()
			if tgs != "":
				tag_tokens.append(tgs)
				if comps.has(tgs) and tgs != "beast_generic" and tgs != "swarm_generic":
					return tgs

	# Direct substring match against configured species/family keys (excluding generics) on
	# specific identifiers (stripped ID, species, display name) before falling back to aliases.
	var specific_candidates: Array[String] = []
	for cand in [stripped, species_raw, name_raw]:
		if cand != "" and not specific_candidates.has(cand):
			specific_candidates.append(cand)
	for cand in specific_candidates:
		for raw_k in comps:
			var k: String = str(raw_k)
			if k == "beast_generic" or k == "swarm_generic":
				continue
			if cand.contains(k):
				return k

	# Curated sub-species and Sprint 2-3 / wild Spirit Beast alias resolution (ordered specific -> broad).
	var alias_pairs: Array = [
		["frost-wolf", "frost_wolf"],
		["frost_wolf", "frost_wolf"],
		["frost wolf", "frost_wolf"],
		["tuyết lang", "frost_wolf"],
		["tuyet_lang", "frost_wolf"],
		["băng nguyên", "frost_wolf"],
		["han_tich", "frost_wolf"],
		["water_dragon", "water_dragon_seal"],
		["dragon", "water_dragon_seal"],
		["serpent", "water_dragon_seal"],
		["linh giao", "water_dragon_seal"],
		["carp", "water_dragon_seal"],
		["linh ngư", "water_dragon_seal"],
		["linh lý", "water_dragon_seal"],
		["phoenix", "phoenix_luan"],
		["luan", "phoenix_luan"],
		["loan", "phoenix_luan"],
		["eagle", "eagle_raptor"],
		["hawk", "eagle_raptor"],
		["roc", "eagle_raptor"],
		["nhai ưng", "eagle_raptor"],
		["linh bằng", "eagle_raptor"],
		["crane", "crane_raptor"],
		["hạc", "crane_raptor"],
		["jade_tiger", "jade_tiger"],
		["tiger", "jade_tiger"],
		["linh hổ", "jade_tiger"],
		["lynx", "lynx_tiger"],
		["linh miêu", "lynx_tiger"],
		["tortoise", "iron_tortoise"],
		["turtle", "iron_tortoise"],
		["linh quy", "iron_tortoise"],
		["cattle", "cattle_turtle"],
		["cow", "cattle_turtle"],
		["ox", "cattle_turtle"],
		["moth", "swarm_generic"],
		["linh nga", "swarm_generic"],
		["stormcloud", "stormcloud_spirit"],
		["storm-maned", "stormcloud_spirit"],
		["lôi vân", "stormcloud_spirit"],
		["horse", "spirit_steed"],
		["mare", "spirit_steed"],
		["steed", "spirit_steed"],
		["linh mã", "spirit_steed"],
		["thiên lý mã", "spirit_steed"],
		["sable", "sable_marten"],
		["marten", "sable_marten"],
		["linh điêu", "sable_marten"],
		["thanh điêu", "sable_marten"],
		["wolf", "wolf_hound"],
		["hound", "wolf_hound"],
		["linh lang", "wolf_hound"],
		["seal", "seal_aquatic"],
		["aquatic", "seal_aquatic"],
		["warden", "stone_warden"],
		["golem", "stone_warden"],
		["swallow", "spirit_bird"],
		["petrel", "spirit_bird"],
		["jay", "spirit_bird"],
		["sparrow", "spirit_bird"],
		["drongo", "spirit_bird"],
		["magpie", "spirit_bird"],
		["kingfisher", "spirit_bird"],
		["bird", "spirit_bird"],
	]
	for cand in specific_candidates:
		for pair in alias_pairs:
			var token: String = str(pair[0])
			var target_k: String = str(pair[1])
			if cand.contains(token) and (comps.is_empty() or comps.has(target_k)):
				return target_k

	# Canonical beast family fallback (guaranteed non-generic for all 8 Spirit Beast families).
	if family_raw != "":
		if comps.has(family_raw):
			return family_raw
		for pair in alias_pairs:
			var token_f: String = str(pair[0])
			var target_f: String = str(pair[1])
			if family_raw.contains(token_f) and (comps.is_empty() or comps.has(target_f)):
				return target_f

	# Tag-based alias resolution for legacy recordings lacking family/species fields.
	if not tag_tokens.is_empty():
		var tag_hay: String = " ".join(tag_tokens)
		for pair in alias_pairs:
			var token_t: String = str(pair[0])
			var target_t: String = str(pair[1])
			if tag_hay.contains(token_t) and (comps.is_empty() or comps.has(target_t)):
				return target_t

	var fallback: String = "swarm_generic" if is_swarm else "beast_generic"
	if not comps.is_empty() and not comps.has(fallback):
		var alt: String = "beast_generic" if is_swarm else "swarm_generic"
		if comps.has(alt):
			return alt
	return fallback


static func _layer_priority(tier: int, role: String) -> int:
	var role_bonus: int = 2
	match role:
		"hero":
			role_bonus = 9
		"shatter":
			role_bonus = 8
		"impact", "companion":
			role_bonus = 6
		"resonance":
			role_bonus = 4
		"elem", "raise", "absorb":
			role_bonus = 3
		"cast":
			role_bonus = 1
	return clampi(tier, 0, 3) * 10 + role_bonus


static func _fallback_elem_stem(elem_slug: String) -> String:
	match elem_slug:
		"fire":
			return "combat/elem/fire_flare"
		"wood":
			return "combat/elem/wood_bloom"
		"water":
			return "combat/elem/water_surge"
		"earth":
			return "combat/elem/earth_crack"
		"metal":
			return "combat/elem/metal_shing"
		"ice":
			return "combat/elem/ice_freeze"
		"wind":
			return "combat/elem/wind_gust"
		"thunder":
			return "combat/elem/lightning_arc"
		"chaos":
			return "combat/elem/chaos_warp"
		"soul":
			return "combat/elem/soul_wail"
		_:
			return "combat/elem/phys_whoosh"


static func _fallback_impact_stem(elem_slug: String) -> String:
	match elem_slug:
		"fire":
			return "combat/impact/fire_burst"
		"wood":
			return "combat/impact/palm_thud"
		"water":
			return "combat/impact/water_splash"
		"earth":
			return "combat/impact/stone_crush"
		"metal":
			return "combat/impact/slash_cut"
		"ice":
			return "combat/impact/ice_shatter"
		"wind":
			return "combat/impact/slash_cut"
		"thunder":
			return "combat/impact/lightning_crack"
		"chaos":
			return "combat/impact/seal_thump"
		"soul":
			return "combat/impact/soul_rend"
		_:
			return "combat/impact/slash_cut"


static func _fallback_resonance_stem(elem_slug: String) -> String:
	match elem_slug:
		"thunder":
			return "combat/resonance/thunder_roll"
		"earth":
			return "combat/resonance/earth_tremor"
		"ice":
			return "combat/resonance/frost_echo"
		"wind":
			return "combat/resonance/wind_howl"
		"fire":
			return "combat/resonance/phoenix_cry"
		"metal":
			return "combat/resonance/sword_hum"
		"chaos", "soul":
			return "combat/resonance/void_drone"
		"wood", "water":
			return "combat/resonance/jade_chime"
		_:
			return "combat/resonance/bronze_gong"


static func _has_word_token(hay: String, token: String) -> bool:
	var norm: String = hay.replace("-", " ").replace("_", " ").replace("/", " ").replace(":", " ")
	for part in norm.split(" ", false):
		if part == token:
			return true
	return false


## Resolves weapon-family basic-attack stems (`cast`, `impact`, `cast_pitch`, `impact_pitch`)
## from [param meta] (`weapon_class`, `weapon_kind`, `weapon`, `weapon_tags`) using shipped combat stems.
static func _resolve_weapon_basic_stems(meta: Dictionary) -> Dictionary:
	var tokens: Array[String] = []
	for k in ["weapon_class", "weapon_kind", "weapon"]:
		var raw_v: Variant = meta.get(k, null)
		if raw_v is String and str(raw_v).strip_edges() != "":
			tokens.append(str(raw_v).strip_edges().to_lower())
		elif raw_v is Dictionary:
			var wd: Dictionary = raw_v as Dictionary
			for wk in ["weapon_class", "kind", "class", "id", "name"]:
				var wv: String = str(wd.get(wk, "")).strip_edges().to_lower()
				if wv != "":
					tokens.append(wv)
			var wt_raw: Variant = wd.get("tags", [])
			if wt_raw is Array:
				for wt in wt_raw as Array:
					var wts: String = str(wt).strip_edges().to_lower()
					if wts != "":
						tokens.append(wts)
	for tk in ["weapon_tags", "tags"]:
		var raw_t: Variant = meta.get(tk, null)
		if raw_t is Array:
			for it in raw_t as Array:
				var ts: String = str(it).strip_edges().to_lower()
				if ts != "":
					tokens.append(ts)
		elif raw_t is String and str(raw_t).strip_edges() != "":
			tokens.append(str(raw_t).strip_edges().to_lower())
	var hay: String = " ".join(tokens)
	if hay != "":
		for kw in ["spear", "lance", "pike", "bow", "arrow", "needle", "dagger", "dart", "thuong"]:
			if _has_word_token(hay, kw):
				return {
					"cast": "combat/cast/spear_thrust",
					"impact": "combat/impact/pierce_stab",
					"cast_pitch": 1.04,
					"impact_pitch": 1.04,
				}
		for kw in ["staff", "polearm", "quarterstaff", "rod", "club", "blunt", "hammer", "mace", "halberd", "con"]:
			if _has_word_token(hay, kw):
				return {
					"cast": "combat/cast/heavy_swing",
					"impact": "combat/impact/seal_thump",
					"cast_pitch": 0.94,
					"impact_pitch": 0.92,
				}
		for kw in ["saber", "sabre", "cleaver", "broadblade", "axe", "heavy", "dao"]:
			if _has_word_token(hay, kw):
				return {
					"cast": "combat/cast/blade_draw",
					"impact": "combat/impact/heavy_cleave",
					"cast_pitch": 0.92,
					"impact_pitch": 0.95,
				}
		for kw in ["sword", "blade", "rapier", "kiem"]:
			if _has_word_token(hay, kw):
				return {
					"cast": "combat/cast/sword_whip",
					"impact": "combat/impact/slash_cut",
					"cast_pitch": 1.04,
					"impact_pitch": 1.04,
				}
		for kw in ["unarmed", "palm", "fist", "claw", "hand", "chuong", "quyen"]:
			if _has_word_token(hay, kw):
				return {
					"cast": "combat/cast/palm_gather",
					"impact": "combat/impact/palm_thud",
					"cast_pitch": 1.0,
					"impact_pitch": 1.0,
				}
		for kw in ["guqin", "zither", "lute", "flute", "instrument", "qin"]:
			if _has_word_token(hay, kw):
				return {
					"cast": "combat/cast/guqin_pluck",
					"impact": "combat/impact/guqin_chord",
					"cast_pitch": 1.0,
					"impact_pitch": 1.0,
				}
		for kw in ["chain", "whip", "rope"]:
			if _has_word_token(hay, kw):
				return {
					"cast": "combat/cast/chain_rattle",
					"impact": "combat/impact/chain_clank",
					"cast_pitch": 1.0,
					"impact_pitch": 1.0,
				}
		for kw in ["talisman", "seal", "brush", "fan", "scroll"]:
			if _has_word_token(hay, kw):
				return {
					"cast": "combat/cast/talisman_snap",
					"impact": "combat/impact/prism_chime",
					"cast_pitch": 1.02,
					"impact_pitch": 1.0,
				}
	return {
		"cast": "combat/cast/blade_draw",
		"impact": "combat/impact/slash_cut",
		"cast_pitch": 1.0,
		"impact_pitch": 1.0,
	}


static func _build_fallback_art_recipe(art_id: String, meta: Dictionary) -> Dictionary:
	var tier: int = clampi(int(meta.get("tier", 0)), 0, 3)
	var raw_elem: String = str(meta.get("element", "phys")).strip_edges().to_lower()
	if raw_elem == "":
		raw_elem = "phys"
	var elem_slug: String = _normalize_elem_slug(raw_elem)
	var weapon_stems: Dictionary = _resolve_weapon_basic_stems(meta)
	var use_weapon_impact: bool = (
		art_id == "basic_attack" or elem_slug == "phys" or elem_slug == "physical"
	)
	var cast_stem: String = str(weapon_stems.get("cast", "combat/cast/blade_draw"))
	var cast_pitch: float = float(weapon_stems.get("cast_pitch", 1.0))
	var impact_stem: String = (
		str(weapon_stems.get("impact", "combat/impact/slash_cut"))
		if use_weapon_impact
		else _fallback_impact_stem(elem_slug)
	)
	var impact_pitch: float = float(weapon_stems.get("impact_pitch", 1.0)) if use_weapon_impact else 1.0
	var layers: Array[Dictionary] = [
		{
			"role": "cast",
			"stem": cast_stem,
			"delay_ms": 0,
			"pitch_scale": cast_pitch,
			"gain_db": -2.0,
			"lowpass_hz": 0.0,
		},
	]
	if tier >= 1:
		layers.append(
			{
				"role": "elem",
				"stem": _fallback_elem_stem(elem_slug),
				"delay_ms": 30,
				"pitch_scale": 1.0,
				"gain_db": -1.5,
				"lowpass_hz": 0.0,
			}
		)
	layers.append(
		{
			"role": "impact",
			"stem": impact_stem,
			"delay_ms": 60,
			"pitch_scale": impact_pitch,
			"gain_db": 0.0,
			"lowpass_hz": 0.0,
		}
	)
	if tier >= 2:
		layers.append(
			{
				"role": "resonance",
				"stem": _fallback_resonance_stem(elem_slug),
				"delay_ms": 110,
				"pitch_scale": 0.95,
				"gain_db": -1.0,
				"lowpass_hz": 2400.0,
			}
		)
	return {
		"art_id": art_id,
		"tier": tier,
		"element": elem_slug,
		"hero_clip": "",
		"music_duck_db": TIER3_DUCK_DB_NORMAL if tier >= 3 else 0.0,
		"music_duck_ms": DEFAULT_TIER3_DUCK_MS if tier >= 3 else 0,
		"layers": layers,
	}


static func _build_fallback_tribulation_recipe() -> Dictionary:
	return {
		"tier": 3,
		"element": "thunder",
		"hero_clip": "combat/hero/tribulation_strike",
		"music_duck_db": TIER3_DUCK_DB_NORMAL,
		"music_duck_ms": 1000,
		"layers": [
			{
				"role": "cast",
				"stem": "combat/cast/qi_channel",
				"delay_ms": 0,
				"pitch_scale": 0.95,
				"gain_db": -1.0,
				"lowpass_hz": 0.0,
			},
			{
				"role": "elem",
				"stem": "combat/elem/lightning_crackle",
				"delay_ms": 35,
				"pitch_scale": 1.0,
				"gain_db": 0.0,
				"lowpass_hz": 0.0,
			},
			{
				"role": "impact",
				"stem": "combat/impact/lightning_crack",
				"delay_ms": 80,
				"pitch_scale": 0.92,
				"gain_db": 0.0,
				"lowpass_hz": 0.0,
			},
			{
				"role": "resonance",
				"stem": "combat/resonance/thunder_roll",
				"delay_ms": 140,
				"pitch_scale": 0.88,
				"gain_db": -1.5,
				"lowpass_hz": 1800.0,
			},
		],
	}
