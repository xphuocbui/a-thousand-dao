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
const TILE_BIOME_ART_PATH := "res://assets/data/tile_biome_art.json"

static var _index: Dictionary = {}
static var _cache: Dictionary = {}
static var _loaded_trib_ref: Array = []
static var _loaded_cast_ref: Array = []
static var _tile_biome_art: Dictionary = {}


## Returns the 3-stage cultivator portrait aging stage for portrait fields [param f] (from [method GameQuery.portrait_of]):
## 0 = Young (age < 24, not old), 1 = Prime (age >= 24 and < 92% of lifespan, not old),
## 2 = Old (>= 92% of lifespan, aged_old == true, or look == "elder").
static func phase_for(f: Dictionary) -> int:
	var ao_v: Variant = f.get("aged_old", false)
	if ao_v is bool and (ao_v as bool):
		return 2
	if f.has("lifespan_frac") and float(f.get("lifespan_frac", 0.0)) >= 0.92:
		return 2
	var look: String = str(f.get("look", ""))
	if look == "elder":
		return 2
	if f.has("age"):
		var age_v: float = float(f.get("age", 16.0))
		if age_v < 24.0:
			return 0
		return 1
	if look == "prime":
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
		var cast_raw: Variant = _index.get("cast", null)
		var cast_arr: Array = cast_raw as Array if cast_raw is Array else []
		var check_stage_res: bool = not (cast_raw is Array and not is_same(cast_raw, _loaded_cast_ref))
		var base_stage: int = clampi(int(f.get("base_stage", 0)), 0, 2)
		var stage: int = maxi(base_stage, phase_for(f))
		if stage <= base_stage:
			return ("cast/" + cast) if cast_arr.has(cast) else ""
		if stage >= 2:
			var p2_key: String = cast + "__p2"
			if cast_arr.has(p2_key) and (not check_stage_res or ResourceLoader.exists(DIR + "cast/" + p2_key + ".webp")):
				return "cast/" + p2_key
			var p1_key: String = cast + "__p1"
			if (
				base_stage == 0
				and cast_arr.has(p1_key)
				and (not check_stage_res or ResourceLoader.exists(DIR + "cast/" + p1_key + ".webp"))
			):
				return "cast/" + p1_key
			return ("cast/" + cast) if cast_arr.has(cast) else ""
		if stage == 1:
			var p1_key: String = cast + "__p1"
			if cast_arr.has(p1_key) and (not check_stage_res or ResourceLoader.exists(DIR + "cast/" + p1_key + ".webp")):
				return "cast/" + p1_key
			return ("cast/" + cast) if cast_arr.has(cast) else ""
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


const TILE_ART_DIR := "res://assets/art/tiles/"

static func _is_v2_tile_manifest(manifest: Dictionary) -> bool:
	return int(manifest.get("schema_version", 1)) == 2 and manifest.get("tiles", null) is Array


static func _tile_ctx_coords(ctx: Dictionary) -> Vector2i:
	if ctx.has("tx") or ctx.has("ty"):
		return Vector2i(int(ctx.get("tx", 0)), int(ctx.get("ty", 0)))
	var tile_v: Variant = ctx.get("tile", null)
	if tile_v is Vector2i:
		return tile_v as Vector2i
	if tile_v is Array and (tile_v as Array).size() >= 2:
		return Vector2i(int((tile_v as Array)[0]), int((tile_v as Array)[1]))
	return Vector2i.ZERO


static func _score_tile_card(
	card: Dictionary,
	biome: String,
	climate_band: String,
	elevation_band: String,
	has_river: bool,
	has_road: bool,
	is_coastal: bool,
	dev_tier: String,
	tile_features: Dictionary,
	good_hint: String
) -> int:
	var score: int = 0
	var card_climate: Array = Array(card.get("climate", []))
	if climate_band != "":
		if card_climate.has(climate_band):
			score += 4
		elif not card_climate.is_empty():
			score -= 3

	var card_dev: Array = Array(card.get("dev_tier", []))
	var card_geo: Array = Array(card.get("geography", []))
	var card_feats: Array = Array(card.get("features", []))
	if dev_tier != "":
		if card_dev.has(dev_tier):
			score += 3
		if dev_tier == "wild" and not has_road:
			if (not card_dev.is_empty() and not card_dev.has("wild")) or card_geo.has("road"):
				score -= 12
		elif dev_tier == "rural" and not has_road:
			if card_dev.has("settled") and not card_dev.has("rural") and not card_dev.has("wild"):
				score -= 6

	if card_geo.has("coastal"):
		if is_coastal or biome == "sea":
			score += 4
		else:
			score -= 10

	if card_geo.has("river") or card_feats.has("river"):
		if has_river:
			score += 4
		else:
			score -= 8

	if card_geo.has("road"):
		if has_road:
			score += 4
		elif dev_tier == "wild":
			score -= 10

	if elevation_band != "" and Array(card.get("elevation", [])).has(elevation_band):
		score += 2

	for raw_fk in card_feats:
		var fk: String = str(raw_fk).strip_edges().to_lower()
		if fk == "" or fk == "river":
			continue
		if tile_features.has(fk):
			score += 5
		else:
			score -= 10

	if good_hint != "" and str(card.get("good_hint", "")).strip_edges().to_lower() == good_hint:
		score += 1

	return score


## Selects the best-matching tagged v2 tile card record for tile context [param ctx] (as returned in
## `GameQuery.tile_land_details(...)["art_context"]`). Pass [param manifest_override] in unit tests to score
## against an in-memory v2 manifest without touching `assets/data/tile_biome_art.json` on disk.
## Returns `{}` when the active manifest is legacy v1 (`schema_version != 2`) or has no cards.
static func select_tile_card(ctx: Dictionary, manifest_override: Dictionary = {}) -> Dictionary:
	var manifest: Dictionary = manifest_override
	if manifest.is_empty():
		_load_tile_biome_art()
		manifest = _tile_biome_art
	if not _is_v2_tile_manifest(manifest):
		return {}

	var tiles: Array = manifest["tiles"] as Array
	if tiles.is_empty():
		return {}

	var biome: String = str(ctx.get("biome", "")).strip_edges().to_lower().replace(" ", "_")
	var coords: Vector2i = _tile_ctx_coords(ctx)

	var candidates: Array = []
	for raw_card in tiles:
		if raw_card is Dictionary:
			var card: Dictionary = raw_card as Dictionary
			var cb: String = str(card.get("biome", "")).strip_edges().to_lower().replace(" ", "_")
			if cb == biome:
				candidates.append(card)
	if candidates.is_empty():
		var def_v: Variant = manifest.get("default", null)
		if def_v is Array and not (def_v as Array).is_empty():
			var def_set: Dictionary = {}
			for did in def_v as Array:
				def_set[str(did)] = true
			for raw_card in tiles:
				if raw_card is Dictionary and def_set.has(str((raw_card as Dictionary).get("id", ""))):
					candidates.append(raw_card as Dictionary)
	if candidates.is_empty():
		for raw_card in tiles:
			if raw_card is Dictionary:
				candidates.append(raw_card as Dictionary)
	if candidates.is_empty():
		return {}

	var climate_band: String = str(ctx.get("climate_band", "")).strip_edges().to_lower()
	if climate_band == "" and ctx.has("temp_c"):
		var tc: float = float(ctx.get("temp_c", 12.0))
		climate_band = "cold" if tc < 6.0 else ("warm" if tc > 17.0 else "mild")
	var elevation_band: String = str(ctx.get("elevation_band", "")).strip_edges().to_lower()
	if elevation_band == "" and ctx.has("elevation_m"):
		var em: int = int(ctx.get("elevation_m", 0))
		elevation_band = "low" if em < 350 else ("high" if em >= 1400 else "mid")

	var has_river: bool = bool(ctx.get("has_river", false))
	var has_road: bool = bool(ctx.get("has_road", false))
	var is_coastal: bool = bool(ctx.get("is_coastal", false))
	var dev_tier: String = str(ctx.get("dev_tier", "")).strip_edges().to_lower()
	var good_hint: String = str(ctx.get("good_hint", "")).strip_edges().to_lower()
	var tile_features: Dictionary = {}
	var raw_feats: Variant = ctx.get("features", null)
	if raw_feats is Array or raw_feats is PackedStringArray:
		for rf in raw_feats:
			var fn: String = str(rf).strip_edges().to_lower()
			if fn != "":
				tile_features[fn] = true
	if tile_features.has("river"):
		has_river = true

	var best_score: int = -999999
	var winners: Array = []
	for c_v in candidates:
		var card: Dictionary = c_v as Dictionary
		var sc: int = _score_tile_card(
			card,
			biome,
			climate_band,
			elevation_band,
			has_river,
			has_road,
			is_coastal,
			dev_tier,
			tile_features,
			good_hint
		)
		if sc > best_score:
			best_score = sc
			winners = [card]
		elif sc == best_score:
			winners.append(card)

	if winners.is_empty():
		return {}
	var h: int = absi(RngUtils.stable_hash("%s:%d:%d" % [biome, coords.x, coords.y]))
	return (winners[h % winners.size()] as Dictionary).duplicate(true)


## Returns a deterministic 16:9 landscape painting for tile context [param ctx] (as returned in
## `GameQuery.tile_land_details(...)["art_context"]`). Uses tag-scored v2 card selection when
## `assets/data/tile_biome_art.json` (or [param manifest_override]) is `schema_version: 2`, and falls back
## seamlessly to legacy v1 [method tile_painting] otherwise.
static func tile_painting_for(ctx: Dictionary, manifest_override: Dictionary = {}) -> Texture2D:
	var manifest: Dictionary = manifest_override
	if manifest.is_empty():
		_load_tile_biome_art()
		manifest = _tile_biome_art
	if _is_v2_tile_manifest(manifest):
		var card: Dictionary = select_tile_card(ctx, manifest)
		var path: String = str(card.get("path", "")).strip_edges()
		if path == "":
			return null
		if not _cache.has(path):
			_cache[path] = _load_portrait_texture(path)
		return _cache[path] as Texture2D
	var biome: String = str(ctx.get("biome", ""))
	var coords: Vector2i = _tile_ctx_coords(ctx)
	return tile_painting(biome, coords.x, coords.y)


## Picks a deterministic natural landscape place continent id for a tile of [param biome_key]
## at coordinates ([param tx], [param ty]) from legacy v1 `assets/data/tile_biome_art.json`, or -1 when
## unavailable or when using a v2 tagged tile art manifest.
static func tile_painting_id(biome_key: String, tx: int, ty: int) -> int:
	_load_tile_biome_art()
	if _is_v2_tile_manifest(_tile_biome_art):
		return -1
	var norm: String = biome_key.strip_edges().to_lower().replace(" ", "_")
	var biomes_v: Variant = _tile_biome_art.get("biomes", null)
	var pool: Array = []
	if biomes_v is Dictionary and (biomes_v as Dictionary).has(norm):
		var raw_pool: Variant = (biomes_v as Dictionary)[norm]
		if raw_pool is Array:
			pool = raw_pool as Array
	if pool.is_empty():
		var def_v: Variant = _tile_biome_art.get("default", null)
		if def_v is Array:
			pool = def_v as Array
	if pool.is_empty():
		return -1
	var h: int = absi(RngUtils.stable_hash("%s:%d:%d" % [norm, tx, ty]))
	var picked: Variant = pool[h % pool.size()]
	return int(picked) if (picked is int or picked is float) else -1


## Returns a deterministic 16:9 landscape painting for a tile of [param biome_key]
## at coordinates ([param tx], [param ty]), or null when unavailable. Supports both legacy v1
## (place continent IDs) and v2 (tagged `assets/art/tiles/<id>.webp` cards).
static func tile_painting(biome_key: String, tx: int, ty: int) -> Texture2D:
	_load_tile_biome_art()
	if _is_v2_tile_manifest(_tile_biome_art):
		return tile_painting_for({"biome": biome_key, "tx": tx, "ty": ty, "dev_tier": "wild"})
	var cid: int = tile_painting_id(biome_key, tx, ty)
	return place_painting(cid) if cid >= 0 else null


## Clears the cached tile biome art manifest and cached `res://assets/art/tiles/` textures (for tests or reload).
static func clear_tile_art_cache() -> void:
	_tile_biome_art = {}
	for k in _cache.keys():
		if str(k).begins_with(TILE_ART_DIR):
			_cache.erase(k)


static func _load_tile_biome_art() -> void:
	if not _tile_biome_art.is_empty():
		return
	var f := FileAccess.open(TILE_BIOME_ART_PATH, FileAccess.READ)
	if f == null:
		_tile_biome_art = {"biomes": {}, "default": []}
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_tile_biome_art = parsed as Dictionary
	else:
		_tile_biome_art = {"biomes": {}, "default": []}


static func _load_index() -> void:
	if not _index.is_empty():
		return
	var f := FileAccess.open(INDEX, FileAccess.READ)
	if f == null:
		_index = {"type": [], "cast": [], "tribulation": []}
		_loaded_trib_ref = _index["tribulation"]
		_loaded_cast_ref = _index["cast"]
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	_index = d if d is Dictionary else {"type": [], "cast": [], "tribulation": []}
	if not (_index.get("tribulation", null) is Array):
		_index["tribulation"] = []
	if not (_index.get("cast", null) is Array):
		_index["cast"] = []
	_loaded_trib_ref = _index["tribulation"]
	_loaded_cast_ref = _index["cast"]


## Forgets the index and cache (tests, or after the set is re-installed).
static func reset() -> void:
	_index = {}
	_cache = {}
	_loaded_trib_ref = []
	_loaded_cast_ref = []
	_tile_biome_art = {}
