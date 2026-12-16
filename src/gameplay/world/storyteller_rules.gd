class_name StorytellerRules
extends RefCounted
## World Storyteller Rules (`world:w_storyteller_rules`) for Observer & God Mode (#50 Rule 7d,
## Living World Grand-Sim v2 Story S1.1; ADR-0017).
##
## Persists 6 clamped scalar simulation multipliers, a preset label (`standard`, `peaceful_dao`,
## `turbulent_jianghu`, `cataclysmic_chaos`, or `custom`), and explicit `bypass_caps: bool` inside
## `WorldDB` table `"world"` under `id = "w_storyteller_rules"` (`SAVE_VERSION = 3`, zero new tables).
##
## Fast read helpers (`mult`, `is_bypass_caps`, `get_rules`) are strictly allocation-free on default
## `1.0x` lookups and backward-compatible on legacy saves lacking `w_storyteller_rules`.

const RECORD_ID := "w_storyteller_rules"
const DEFAULT_PRESET := "standard"
const CUSTOM_PRESET := "custom"

const DIAL_KEYS: PackedStringArray = [
	"mortality_mult",
	"breakthrough_mult",
	"qi_mult",
	"war_mult",
	"arc_tempo_mult",
	"crisis_freq_mult",
]

const DEFAULT_BOUNDS := {
	"mortality_mult": [0.5, 2.0],
	"breakthrough_mult": [0.5, 2.0],
	"qi_mult": [0.5, 2.0],
	"war_mult": [0.5, 2.0],
	"arc_tempo_mult": [0.5, 2.5],
	"crisis_freq_mult": [0.5, 2.5],
}

const DEFAULT_PRESETS := {
	"standard": {
		"mortality_mult": 1.0,
		"breakthrough_mult": 1.0,
		"qi_mult": 1.0,
		"war_mult": 1.0,
		"arc_tempo_mult": 1.0,
		"crisis_freq_mult": 1.0,
		"bypass_caps": false,
	},
	"peaceful_dao": {
		"mortality_mult": 0.7,
		"breakthrough_mult": 1.15,
		"qi_mult": 1.15,
		"war_mult": 0.6,
		"arc_tempo_mult": 0.85,
		"crisis_freq_mult": 0.6,
		"bypass_caps": false,
	},
	"turbulent_jianghu": {
		"mortality_mult": 1.25,
		"breakthrough_mult": 1.1,
		"qi_mult": 1.0,
		"war_mult": 1.4,
		"arc_tempo_mult": 1.5,
		"crisis_freq_mult": 1.4,
		"bypass_caps": false,
	},
	"cataclysmic_chaos": {
		"mortality_mult": 1.75,
		"breakthrough_mult": 1.35,
		"qi_mult": 1.3,
		"war_mult": 1.9,
		"arc_tempo_mult": 2.2,
		"crisis_freq_mult": 2.2,
		"bypass_caps": false,
	},
}

static var _cached_gd_id: int = -1
static var _cached_bounds: Dictionary = {}
static var _cached_presets: Dictionary = {}


## Returns a fresh canonical default `world:w_storyteller_rules` record (`1.0x` across all dials,
## `preset = "standard"`, `bypass_caps = false`).
static func default_rules() -> Dictionary:
	return {
		"id": RECORD_ID,
		"preset": DEFAULT_PRESET,
		"mortality_mult": 1.0,
		"breakthrough_mult": 1.0,
		"qi_mult": 1.0,
		"war_mult": 1.0,
		"arc_tempo_mult": 1.0,
		"crisis_freq_mult": 1.0,
		"bypass_caps": false,
	}


## Returns `{min, max}` bounds for [param key] from `observer_mode.json` (falling back to code defaults).
static func bounds_for(key: String, gd: GameData = null) -> Vector2:
	var bmap: Dictionary = _resolve_bounds(gd)
	var pair_v: Variant = bmap.get(key, null)
	if pair_v is Array and (pair_v as Array).size() >= 2:
		var lo: float = float((pair_v as Array)[0])
		var hi: float = float((pair_v as Array)[1])
		return Vector2(lo, maxf(lo, hi))
	var def_v: Variant = DEFAULT_BOUNDS.get(key, null)
	if def_v is Array and (def_v as Array).size() >= 2:
		return Vector2(float((def_v as Array)[0]), float((def_v as Array)[1]))
	return Vector2(0.5, 2.0)


## Returns all available preset names (`standard`, `peaceful_dao`, `turbulent_jianghu`, `cataclysmic_chaos`).
static func preset_names(gd: GameData = null) -> PackedStringArray:
	var pmap: Dictionary = _resolve_presets(gd)
	var out := PackedStringArray()
	for canonical in ["standard", "peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos"]:
		if pmap.has(canonical):
			out.append(canonical)
	for k in pmap.keys():
		var ks: String = str(k)
		if not out.has(ks):
			out.append(ks)
	return out


## Returns `true` when [param preset_id] names a known Storyteller preset.
static func has_preset(preset_id: String, gd: GameData = null) -> bool:
	var clean: String = preset_id.strip_edges().to_lower()
	return clean != "" and _resolve_presets(gd).has(clean)


## Returns a clamped canonical rules Dictionary for [param preset_id] (or `{}` if unrecognized).
static func preset_rules(
	preset_id: String, gd: GameData = null, bypass_caps: Variant = null
) -> Dictionary:
	var clean: String = preset_id.strip_edges().to_lower()
	var pmap: Dictionary = _resolve_presets(gd)
	var entry_v: Variant = pmap.get(clean, null)
	if not (entry_v is Dictionary):
		return {}
	var raw: Dictionary = (entry_v as Dictionary).duplicate(true)
	raw["preset"] = clean
	if bypass_caps != null:
		raw["bypass_caps"] = bool(bypass_caps)
	return clamp_rules(raw, gd)


## Strictly clamps and normalizes [param raw] into a canonical `world:w_storyteller_rules` record.
## Non-numeric or non-finite (`NaN`/`Inf`) dial values fall back safely to `1.0` before clamping.
static func clamp_rules(raw: Dictionary, gd: GameData = null) -> Dictionary:
	var bmap: Dictionary = _resolve_bounds(gd)
	var raw_preset_v: Variant = raw.get("preset", raw.get("preset_id", DEFAULT_PRESET))
	var preset_s: String = (
		str(raw_preset_v).strip_edges().to_lower() if raw_preset_v != null else DEFAULT_PRESET
	)
	if preset_s == "":
		preset_s = DEFAULT_PRESET
	elif preset_s != CUSTOM_PRESET and not _resolve_presets(gd).has(preset_s):
		preset_s = CUSTOM_PRESET

	var out := {
		"id": RECORD_ID,
		"preset": preset_s,
	}
	for key in DIAL_KEYS:
		var pair_v: Variant = bmap.get(key, DEFAULT_BOUNDS.get(key, [0.5, 2.0]))
		var lo: float = 0.5
		var hi: float = 2.0
		if pair_v is Array and (pair_v as Array).size() >= 2:
			lo = float((pair_v as Array)[0])
			hi = maxf(lo, float((pair_v as Array)[1]))
		var val: float = 1.0
		if raw.has(key):
			val = _coerce_finite_float(raw[key], 1.0)
		out[key] = clampf(val, lo, hi)
	out["bypass_caps"] = _coerce_bool(raw.get("bypass_caps", false))
	return out


## Ensures `world:w_storyteller_rules` exists in [param db] with clamped canonical values.
## Preserves any existing values when already present; writes defaults when absent.
static func ensure_default(db: WorldDB, gd: GameData = null) -> Dictionary:
	if db == null:
		return default_rules()
	var world_tbl: Dictionary = db.table_view("world")
	var raw_v: Variant = world_tbl.get(RECORD_ID, null)
	if raw_v is Dictionary:
		var clamped: Dictionary = clamp_rules(raw_v as Dictionary, gd)
		if (raw_v as Dictionary) != clamped:
			db.put("world", clamped)
		return clamped
	var fresh: Dictionary = default_rules()
	db.put("world", fresh)
	return fresh


## Applies [param updates] (optional `preset`/`preset_id` base plus any explicit dial or
## `bypass_caps` overrides) onto `world:w_storyteller_rules` in [param db] and returns the stored
## clamped record.
static func apply_rules(db: WorldDB, updates: Dictionary, gd: GameData = null) -> Dictionary:
	var base: Dictionary = get_rules(db, gd)
	var req_preset_v: Variant = updates.get("preset", updates.get("preset_id", null))
	var req_preset: String = (
		str(req_preset_v).strip_edges().to_lower() if req_preset_v != null else ""
	)
	var merged: Dictionary
	var applied_named_preset: bool = false
	if req_preset != "" and has_preset(req_preset, gd):
		merged = preset_rules(req_preset, gd)
		merged["bypass_caps"] = bool(base.get("bypass_caps", false))
		applied_named_preset = true
	else:
		merged = base.duplicate(true)
		if req_preset == CUSTOM_PRESET:
			merged["preset"] = CUSTOM_PRESET

	var any_dial_override: bool = false
	for key in DIAL_KEYS:
		if updates.has(key):
			merged[key] = updates[key]
			any_dial_override = true
	if updates.has("bypass_caps"):
		merged["bypass_caps"] = _coerce_bool(updates["bypass_caps"])

	if any_dial_override and not applied_named_preset and req_preset == "":
		merged["preset"] = CUSTOM_PRESET

	var clamped: Dictionary = clamp_rules(merged, gd)
	if db != null:
		db.put("world", clamped)
	return clamped


## Pure read helper returning the clamped `world:w_storyteller_rules` record for [param db]
## without mutating [param db] (legacy saves lacking the record return safe `1.0x` defaults).
static func get_rules(db: WorldDB, gd: GameData = null) -> Dictionary:
	if db == null:
		return default_rules()
	var world_tbl: Dictionary = db.table_view("world")
	var raw_v: Variant = world_tbl.get(RECORD_ID, null)
	if not (raw_v is Dictionary):
		return default_rules()
	return clamp_rules(raw_v as Dictionary, gd)


## Fast allocation-free read helper returning the clamped multiplier for [param key] in [param db],
## or `1.0` when absent / legacy save / null db.
static func mult(db: WorldDB, key: String, gd: GameData = null) -> float:
	if db == null or key == "":
		return 1.0
	var world_tbl: Dictionary = db.table_view("world")
	var raw_v: Variant = world_tbl.get(RECORD_ID, null)
	if not (raw_v is Dictionary):
		return 1.0
	var raw_d: Dictionary = raw_v as Dictionary
	if not raw_d.has(key):
		return 1.0
	var val: float = _coerce_finite_float(raw_d[key], 1.0)
	var b: Vector2 = bounds_for(key, gd)
	return clampf(val, b.x, b.y)


## Fast read helper returning `true` iff `world:w_storyteller_rules.bypass_caps` is enabled.
static func is_bypass_caps(db: WorldDB) -> bool:
	if db == null:
		return false
	var world_tbl: Dictionary = db.table_view("world")
	var raw_v: Variant = world_tbl.get(RECORD_ID, null)
	if not (raw_v is Dictionary):
		return false
	return _coerce_bool((raw_v as Dictionary).get("bypass_caps", false))


## Fast check returning `true` iff all 6 scalar multipliers are at default `1.0x`.
static func is_default_multipliers(db: WorldDB) -> bool:
	if db == null:
		return true
	var world_tbl: Dictionary = db.table_view("world")
	var raw_v: Variant = world_tbl.get(RECORD_ID, null)
	if not (raw_v is Dictionary):
		return true
	var raw_d: Dictionary = raw_v as Dictionary
	for key in DIAL_KEYS:
		if raw_d.has(key):
			var v: float = _coerce_finite_float(raw_d[key], 1.0)
			var b: Vector2 = bounds_for(key)
			if not is_equal_approx(clampf(v, b.x, b.y), 1.0):
				return false
	return true


## Evicts cached GameData bounds/preset tables (called in tests or hot reload).
static func clear_cache() -> void:
	_cached_gd_id = -1
	_cached_bounds = {}
	_cached_presets = {}


static func _coerce_finite_float(v: Variant, fallback: float) -> float:
	var t: int = typeof(v)
	if t == TYPE_INT or t == TYPE_FLOAT:
		var f: float = float(v)
		if is_nan(f) or is_inf(f):
			return fallback
		return f
	if t == TYPE_STRING:
		var s: String = (v as String).strip_edges()
		if s.is_valid_float():
			var fs: float = s.to_float()
			if not is_nan(fs) and not is_inf(fs):
				return fs
	return fallback


static func _coerce_bool(v: Variant) -> bool:
	if v is bool:
		return v as bool
	if v is int:
		return int(v) != 0
	if v is float:
		var f: float = float(v)
		return not is_nan(f) and f != 0.0
	if v is String:
		var s: String = (v as String).strip_edges().to_lower()
		return s == "true" or s == "1" or s == "yes"
	return false


static func _ensure_gd_cache(gd: GameData) -> void:
	if gd == null:
		return
	var gid: int = gd.get_instance_id()
	if _cached_gd_id == gid and gd.is_frozen() and not _cached_bounds.is_empty():
		return
	var b_out: Dictionary = {}
	for k in DEFAULT_BOUNDS:
		b_out[k] = (DEFAULT_BOUNDS[k] as Array).duplicate()
	var p_out: Dictionary = {}
	for pk in DEFAULT_PRESETS:
		p_out[pk] = (DEFAULT_PRESETS[pk] as Dictionary).duplicate(true)

	var obs: Dictionary = gd.observer_mode()
	var sr_v: Variant = obs.get("storyteller_rules", null)
	if sr_v is Dictionary:
		var sr: Dictionary = sr_v as Dictionary
		var bv: Variant = sr.get("bounds", null)
		if bv is Dictionary:
			for k in DIAL_KEYS:
				var pair_v: Variant = (bv as Dictionary).get(k, null)
				if pair_v is Array and (pair_v as Array).size() >= 2:
					var lo: float = _coerce_finite_float((pair_v as Array)[0], float((DEFAULT_BOUNDS[k] as Array)[0]))
					var hi: float = _coerce_finite_float((pair_v as Array)[1], float((DEFAULT_BOUNDS[k] as Array)[1]))
					b_out[k] = [lo, maxf(lo, hi)]
		var pv: Variant = sr.get("presets", null)
		if pv is Dictionary:
			for raw_pk in (pv as Dictionary):
				var pk_s: String = str(raw_pk).strip_edges().to_lower()
				var entry_v: Variant = (pv as Dictionary)[raw_pk]
				if pk_s != "" and entry_v is Dictionary:
					p_out[pk_s] = (entry_v as Dictionary).duplicate(true)

	_cached_gd_id = gid
	_cached_bounds = b_out
	_cached_presets = p_out


static func _resolve_bounds(gd: GameData) -> Dictionary:
	if gd != null:
		_ensure_gd_cache(gd)
		if not _cached_bounds.is_empty():
			return _cached_bounds
	return DEFAULT_BOUNDS


static func _resolve_presets(gd: GameData) -> Dictionary:
	if gd != null:
		_ensure_gd_cache(gd)
		if not _cached_presets.is_empty():
			return _cached_presets
	return DEFAULT_PRESETS
