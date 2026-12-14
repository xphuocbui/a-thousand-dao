class_name PlayerSettings
extends RefCounted
## The player's settings (design/ux/game-menu.md; hud.md Tuning Knobs, Player settings): one set for all saves, kept in
## a ConfigFile (default user://settings.cfg), with defaults and ranges from ui_windows.json "settings". A UI-side
## store: nothing in the world reads it. Values are clamped to their ranges on read and on write.

## A setting changed (after it was stored).
signal changed(key: String, value: Variant)
## A setting write was refused by [member change_validator] (e.g. locale switch while BackgroundCall is busy).
signal change_rejected(key: String, value: Variant, reason: String)

## The ConfigFile path.
var path: String = "user://settings.cfg"
## Optional pre-write validator: [code]func(key: String, clamped_value: Variant) -> Dictionary[/code]
## returning [code]{"ok": true}[/code] or [code]{"ok": false, "reason": String}[/code].
var change_validator: Callable = Callable()

var _defs: Dictionary = {}       # key -> {default, min?, max?, options?}
var _file := ConfigFile.new()
var _seen_hint_opens: Dictionary = {}  # ephemeral rate-limit guard: hint_id -> {"season:open": true}


## [param defs] is ui_windows.json "settings" ({key: {default, min, max, options}}); [param file_path] the store ("" =
## in memory only, nothing read or written).
func _init(defs: Dictionary = {}, file_path: String = "user://settings.cfg") -> void:
	path = file_path
	for k in defs:
		if not str(k).begins_with("_") and defs[k] is Dictionary:
			var ks: String = str(k)
			_defs[ks] = (defs[k] as Dictionary).duplicate(true)
			if ks == "fight_speed" and not defs.has("fight_auto_pace"):
				_defs["fight_auto_pace"] = {"default": true}
	if path != "" and FileAccess.file_exists(path):
		_file.load(path)


## Dynamically injects or replaces the allowed [code]options[/code] list for [param key]
## (e.g. injecting [code]l10n_config.json:enabled_locales[/code] plus [code]"en_PSEUDO"[/code]
## into [code]"locale"[/code] before [method value] / [method _clamp] runs; ADR-0010 Decision 3).
func set_options(key: String, options: Array) -> void:
	if not _defs.has(key):
		return
	var d: Dictionary = (_defs[key] as Dictionary).duplicate(true)
	d["options"] = options.duplicate()
	_defs[key] = d


## Detects the initial launch locale from [param os_locale] (defaults to [method OS.get_locale] /
## [method OS.get_locale_language]) constrained to [param enabled_locales] (Rule 8, AC-L10N-12).
## Never mutates stored settings; caller applies only when [code]not is_stored("locale")[/code].
static func detect_boot_locale(enabled_locales: Array, os_locale: String = "", default_locale: String = "en") -> String:
	var allowed: Array[String] = []
	for item in enabled_locales:
		var code: String = str(item).strip_edges()
		if not code.is_empty() and not allowed.has(code):
			allowed.append(code)
	var fallback: String = default_locale if (allowed.is_empty() or allowed.has(default_locale)) else allowed[0]
	var raw: String = os_locale.strip_edges()
	var lang: String = ""
	if raw.is_empty():
		raw = OS.get_locale()
		lang = OS.get_locale_language().to_lower()
	else:
		lang = raw.replace("-", "_").get_slice("_", 0).to_lower()
	var norm: String = raw.replace("-", "_")
	if lang == "vi" and allowed.has("vi"):
		return "vi"
	if lang == "zh":
		var upper: String = norm.to_upper()
		if (upper.contains("TW") or upper.contains("HK") or upper.contains("MO") or upper.contains("HANT")) and allowed.has("zh_TW"):
			return "zh_TW"
		if allowed.has("zh_CN"):
			return "zh_CN"
		if allowed.has("zh_TW"):
			return "zh_TW"
	if allowed.has(norm):
		return norm
	if allowed.has(lang):
		return lang
	return fallback


## The keys this store knows (the data's order).
func keys() -> Array:
	return _defs.keys()


## The definition of [param key] ({default, min, max, options}).
func def(key: String) -> Dictionary:
	return _defs.get(key, {})


## The value of [param key]: the stored one, else the default; clamped to its range or options.
func value(key: String) -> Variant:
	var d: Dictionary = def(key)
	return _clamp(d, _file.get_value("player", key, d.get("default")))


## True when the player has set [param key] (a value is stored, not only the default).
func is_stored(key: String) -> bool:
	return _file.has_section_key("player", key)


## Stores [param v] for [param key] (clamped) and saves the file. Returns the value stored
## (or the unchanged current value when [member change_validator] rejects the write).
func set_value(key: String, v: Variant) -> Variant:
	var d: Dictionary = def(key)
	if d.is_empty():
		return null
	var c: Variant = _clamp(d, v)
	if change_validator.is_valid():
		var check: Variant = change_validator.call(key, c)
		if check is Dictionary and not bool((check as Dictionary).get("ok", true)):
			var reason: String = str((check as Dictionary).get("reason", ""))
			change_rejected.emit(key, c, reason)
			return value(key)
	_file.set_value("player", key, c)
	if key == "new_player_hints":
		_file.set_value("onboarding", "new_player_hints_user_override", true)
	_save_if_persisted()
	changed.emit(key, c)
	return c


## True when the player explicitly toggled `new_player_hints` in Settings (guidance-layer.md Rule 10, F7).
func onboarding_user_override() -> bool:
	return bool(_file.get_value("onboarding", "new_player_hints_user_override", false))


## Sets `[player].new_player_hints` and latches `[onboarding].new_player_hints_user_override = true`.
func set_new_player_hints(enabled: bool) -> bool:
	var val: bool = bool(enabled)
	_file.set_value("player", "new_player_hints", val)
	_file.set_value("onboarding", "new_player_hints_user_override", true)
	_save_if_persisted()
	changed.emit("new_player_hints", val)
	return val


## Resolves `hints_enabled` per Formula F7: explicit user override wins; otherwise `true` on Life 1
## (`lives_completed == 0`) and `false` automatically on Life 2+.
func hints_enabled(lives_completed: int = 0) -> bool:
	if onboarding_user_override():
		var raw: Variant = _file.get_value("player", "new_player_hints", def("new_player_hints").get("default", true))
		return bool(raw)
	return maxi(0, lives_completed) == 0


## True when contextual hint [param hint_id] has been permanently dismissed (taught action or [Got it]).
func hint_dismissed(hint_id: String) -> bool:
	var m: Dictionary = _onboarding_map("hint_dismissed")
	return bool(m.get(hint_id, false))


## Number of distinct `(season_idx, screen_open_id)` views recorded for [param hint_id].
func hint_shown(hint_id: String) -> int:
	var m: Dictionary = _onboarding_map("hint_shown")
	return maxi(0, int(m.get(hint_id, 0)))


## Permanently retires [param hint_id] (sets `[onboarding].hint_dismissed[hint_id] = true`).
func dismiss_hint(hint_id: String) -> void:
	if hint_id == "":
		return
	var m: Dictionary = _onboarding_map("hint_dismissed")
	m[hint_id] = true
	_file.set_value("onboarding", "hint_dismissed", m)
	_save_if_persisted()


## Increments `[onboarding].hint_shown[hint_id]` at most once per distinct `(season_idx, screen_open_id)`
## pair (Formula F7, AC-GL-24). Ignores non-open redraws (`screen_open_id < 0`) and locale-switch
## rebuilds (`is_locale_rebuild == true`). Returns `true` iff `hint_shown[hint_id]` incremented.
func increment_hint_shown(hint_id: String, season_idx: int, screen_open_id: int, is_locale_rebuild: bool = false) -> bool:
	if hint_id == "" or is_locale_rebuild or screen_open_id < 0 or hint_dismissed(hint_id):
		return false
	var open_key: String = "%d:%d" % [season_idx, screen_open_id]
	var bucket: Dictionary = _seen_hint_opens.get(hint_id, {}) as Dictionary
	if bucket.has(open_key):
		return false
	bucket[open_key] = true
	_seen_hint_opens[hint_id] = bucket
	var m: Dictionary = _onboarding_map("hint_shown")
	m[hint_id] = maxi(0, int(m.get(hint_id, 0))) + 1
	_file.set_value("onboarding", "hint_shown", m)
	_save_if_persisted()
	return true


## Clears all dismissed and shown onboarding hint counters (`[Reset Seen Hints]`, AC-GL-24).
func reset_seen_hints() -> void:
	_file.set_value("onboarding", "hint_dismissed", {})
	_file.set_value("onboarding", "hint_shown", {})
	_seen_hint_opens.clear()
	_save_if_persisted()


## Formula F7 display gate: `hints_enabled and not dismissed and shown < hint_max_shows and trigger_active`.
func should_show_hint(hint_id: String, lives_completed: int, trigger_active: bool, hint_max_shows: int = 3) -> bool:
	if hint_id == "" or not trigger_active:
		return false
	if not hints_enabled(lives_completed):
		return false
	if hint_dismissed(hint_id):
		return false
	return hint_shown(hint_id) < maxi(1, hint_max_shows)


## Evaluates a canonical onboarding hint descriptor from `Advisor.onboarding_hint_defs()` against this store.
func evaluate_hint(hint_def: Dictionary, lives_completed: int, trigger_active: bool, hint_max_shows: int = 3) -> Dictionary:
	var hid: String = str(hint_def.get("id", ""))
	var show: bool = should_show_hint(hid, lives_completed, trigger_active, hint_max_shows)
	var out: Dictionary = hint_def.duplicate(true)
	out["should_show"] = show
	out["hints_enabled"] = hints_enabled(lives_completed)
	out["dismissed"] = hint_dismissed(hid)
	out["shown"] = hint_shown(hid)
	out["max_shows"] = maxi(1, hint_max_shows)
	return out


func _onboarding_map(key: String) -> Dictionary:
	var raw: Variant = _file.get_value("onboarding", key, {})
	if raw is Dictionary:
		return (raw as Dictionary).duplicate(true)
	return {}


func _save_if_persisted() -> void:
	if path != "":   # "" keeps the settings in memory only (test runs)
		_file.save(path)


static func _clamp(d: Dictionary, v: Variant) -> Variant:
	var dv: Variant = d.get("default")
	if dv is bool:
		return bool(v) if (v is bool or v is int or v is float) else dv
	if d.has("options"):
		# JSON numbers are floats and Variant equality is typed, so numbers are compared by value
		for o in Array(d.options):
			if (o is float or o is int) and (v is float or v is int) and is_equal_approx(float(o), float(v)):
				return o
			if typeof(o) == typeof(v) and o == v:
				return o
		return dv
	if dv is float or dv is int:
		if not (v is float or v is int):
			return dv
		var x: float = float(v)
		if d.has("min"):
			x = maxf(x, float(d.min))
		if d.has("max"):
			x = minf(x, float(d.max))
		return int(round(x)) if dv is int else x
	return v if typeof(v) == typeof(dv) else dv
