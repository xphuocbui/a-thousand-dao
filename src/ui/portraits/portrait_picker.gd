class_name PortraitPicker
extends RefCounted
## Picks a painted portrait for a person (user decision 2026-11-24: "Set + special characters";
## tools/asset-pipeline/portraits/gen_portraits.py). The fields come from GameQuery.portrait_of: a person of the fixed
## cast gets their own painting; everyone else gets one from the type set, keyed sex_look_dress_tier_variant, the variant
## chosen by a stable hash of the person id so the same person always shows the same face. When a key is missing the
## picker falls back to the loose dress, then to any painting of the same sex, so a box is never empty while the set fills.
## A named cast member without their own painting gets "" (the PlaceholderArt stripes, .claude/rules/ui-code.md).
## Textures are loaded once and cached.

const INDEX := "res://assets/portraits/portraits.json"
const DIR := "res://assets/portraits/"

static var _index: Dictionary = {}
static var _cache: Dictionary = {}
static var _loaded_trib_ref: Array = []


## Returns the life-phase portrait stage (0 = youth/base, 1 = prime/Core, 2 = transcendent/elder)
## for portrait fields [param f] (from [method GameQuery.portrait_of]).
static func phase_for(f: Dictionary) -> int:
	var realm: int = int(f.get("realm", 0))
	var age: int = int(f.get("age", 16))
	var look: String = str(f.get("look", "youth"))
	if realm >= 3 or (realm >= 2 and look == "elder") or age >= 85:
		return 2
	if realm >= 2 or age >= 32 or (look != "youth" and realm >= 1):
		return 1
	return 0


## The portrait key ("tribulation/<key>", "cast/<key>", or "type/<key>") for [param f] (GameQuery.portrait_of), or "" when none is installed.
static func key_for(f: Dictionary) -> String:
	_load_index()
	if f.is_empty():
		return ""
	var trib: String = str(f.get("tribulation", f.get("boss_id", ""))).strip_edges()
	if trib != "":   # a Heavenly Tribulation boss never wears a generic cultivator face
		var trib_raw: Variant = _index.get("tribulation", null)
		var trib_arr: Array = trib_raw as Array if trib_raw is Array else []
		var ph: int = int(f.get("phase", 1))
		var allow_disk_fallback: bool = not (trib_raw is Array and not is_same(trib_raw, _loaded_trib_ref))
		if ph >= 2:
			if trib_arr.has(trib + "__p2"):
				return "tribulation/" + trib + "__p2"
			if allow_disk_fallback:
				var p2: String = DIR + "tribulation/" + trib + "__p2.webp"
				if ResourceLoader.exists(p2) or FileAccess.file_exists(p2):
					return "tribulation/" + trib + "__p2"
		if trib_arr.has(trib):
			return "tribulation/" + trib
		if allow_disk_fallback:
			var p1: String = DIR + "tribulation/" + trib + ".webp"
			if ResourceLoader.exists(p1) or FileAccess.file_exists(p1):
				return "tribulation/" + trib
		return ""
	var cast: String = str(f.get("cast", ""))
	if cast != "":   # a named character never wears a generic face: no painting yet means the placeholder (ui-code.md)
		var cast_arr: Array = Array(_index.get("cast", []))
		var ph: int = phase_for(f)
		if ph >= 2 and cast_arr.has(cast + "__p2"):
			return "cast/" + cast + "__p2"
		if ph >= 1 and cast_arr.has(cast + "__p1"):
			return "cast/" + cast + "__p1"
		return ("cast/" + cast) if cast_arr.has(cast) else ""
	var types: Array = Array(_index.get("type", []))
	var sex: String = str(f.get("sex", "m"))
	for prefix in ["%s_%s_%s_%s_" % [sex, f.get("look", "prime"), f.get("dress", "loose"), f.get("tier", "low")],
			"%s_%s_loose_%s_" % [sex, f.get("look", "prime"), f.get("tier", "low")], "%s_%s_" % [sex, f.get("look", "prime")], sex + "_"]:
		var hits: Array = types.filter(func(k): return str(k).begins_with(prefix))
		if not hits.is_empty():
			return "type/" + str(hits[absi(RngUtils.stable_hash(str(f.get("id", "")))) % hits.size()])
	return ""


## The portrait texture for [param f], or null when no painting is installed.
static func texture_for(f: Dictionary) -> Texture2D:
	if f.is_empty():
		return null
	var direct_path: String = str(f.get("path", "")).strip_edges()
	if direct_path.begins_with(DIR):
		if not _cache.has(direct_path):
			_cache[direct_path] = _load_portrait_texture(direct_path)
		return _cache[direct_path]
	var key: String = key_for(f)
	if key == "":
		return null
	if not _cache.has(key):
		var path: String = DIR + key + ".webp"
		_cache[key] = _load_portrait_texture(path)
	return _cache[key]


## The painted portrait texture for a Heavenly Tribulation boss by [param boss_id] and visual [param phase]
## (1 = stormy-sky vortex, 2 = manifested boss avatar), or null when none is installed.
static func tribulation_texture(boss_id: String, phase: int = 1) -> Texture2D:
	return texture_for({"tribulation": boss_id, "phase": phase}) if boss_id != "" else null


static func _load_portrait_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var loaded: Resource = load(path)
		if loaded is Texture2D:
			return loaded as Texture2D
	if FileAccess.file_exists(path):
		var abs_p: String = ProjectSettings.globalize_path(path)
		if abs_p != "":
			var img := Image.load_from_file(abs_p)
			if img != null and not img.is_empty():
				if not img.has_mipmaps():
					img.generate_mipmaps()
				return ImageTexture.create_from_image(img)
	return null


## The banner painting of a place by its continent id (assets/art/places/<id>.webp), or null.
static func place_painting(continent_id: int) -> Texture2D:
	var path: String = "res://assets/art/places/%d.webp" % continent_id
	if continent_id < 0 or not ResourceLoader.exists(path):
		return null
	if not _cache.has(path):
		_cache[path] = load(path)
	return _cache[path]


static func _load_index() -> void:
	if not _index.is_empty():
		return
	var f := FileAccess.open(INDEX, FileAccess.READ)
	if f == null:
		_index = {"type": [], "cast": [], "tribulation": []}
		_loaded_trib_ref = _index["tribulation"]
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	_index = d if d is Dictionary else {"type": [], "cast": [], "tribulation": []}
	if not (_index.get("tribulation", null) is Array):
		_index["tribulation"] = []
	_loaded_trib_ref = _index["tribulation"]


## Forgets the index and cache (tests, or after the set is re-installed).
static func reset() -> void:
	_index = {}
	_cache = {}
	_loaded_trib_ref = []
