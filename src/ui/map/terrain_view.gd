class_name TerrainView
extends Control
## The map's near terrain drawn by a shader from the game's own data (canvas_map_terrain.gdshader; user 2026-11-23:
## "Paradox-style shader"): biome textures blended by the biome map, lit by the true elevation, the shore at the true
## coast, water coloured by depth, rivers from the river cells. MapView places it behind its own drawing and tells it
## where the map is each time the view changes. Display only.

const SHADER := preload("res://src/ui/map/canvas_map_terrain.gdshader")

static var _noise_tex_cache: ImageTexture = null

var _ready_ok: bool = false


## Loads the baked data in [param dir] (tools/asset-pipeline/map/terrain/bake_data.py) and the texture array; returns
## false (and draws nothing) when a file is missing or malformed.
func load_data(dir: String, knobs: Dictionary = {}) -> bool:
	_ready_ok = false
	var meta_path: String = dir + "/meta.json"
	if not FileAccess.file_exists(meta_path) or not ResourceLoader.exists(dir + "/biomes_array.png"):
		return false
	var meta: Dictionary = _parse_meta(meta_path)
	if meta.is_empty():
		return false
	var w: int = int(meta.get("width", 0))
	var h: int = int(meta.get("height", 0))
	var biome_map: ImageTexture = _raw(dir + "/biome.bin", w, h, Image.FORMAT_R8)
	var coast_map: ImageTexture = _raw(dir + "/coast.bin", w, h, Image.FORMAT_RF)
	var elev_map: ImageTexture = _raw(dir + "/elev.bin", w, h, Image.FORMAT_RF)
	var river_map: ImageTexture = _raw(dir + "/river.bin", w * 2, h * 2, Image.FORMAT_R8)
	var relief_map: ImageTexture = _raw(dir + "/relief.bin", w * 2, h * 2, Image.FORMAT_RG8)
	var biome_tex: Texture = load(dir + "/biomes_array.png") as Texture
	if biome_map == null or coast_map == null or elev_map == null or river_map == null or relief_map == null or biome_tex == null:
		return false
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("biome_map", biome_map)
	mat.set_shader_parameter("coast_map", coast_map)
	mat.set_shader_parameter("elev_map", elev_map)
	mat.set_shader_parameter("river_map", river_map)
	mat.set_shader_parameter("relief_map", relief_map)
	mat.set_shader_parameter("biome_tex", biome_tex)
	if FileAccess.file_exists(dir + "/temp.bin"):   # per game tile: the alive layer's seasonal snow
		var temp_map: ImageTexture = _raw(dir + "/temp.bin", maxi(1, w / 4), maxi(1, h / 4), Image.FORMAT_R8)
		if temp_map != null:
			mat.set_shader_parameter("temp_map", temp_map)
	mat.set_shader_parameter("fine", Vector2(w, h))
	mat.set_shader_parameter("noise_map", _decorrelated_noise_texture())
	for k in knobs:   # ui_hud.json greybox.terrain_shader: any shader uniform by name
		if not str(k).begins_with("_") and k not in ["enabled", "dir"]:
			var v: Variant = knobs[k]
			if v is String and str(v).begins_with("#"):   # colours are written as #rrggbb in the config
				v = Color.from_string(str(v), Color.WHITE)
			elif v is Array and (v as Array).size() == 2:   # a vec2 uniform is written as [x, y]
				v = Vector2(float(v[0]), float(v[1]))
			mat.set_shader_parameter(str(k), v)
	material = mat
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	_ready_ok = true
	queue_redraw()
	return true


var _layers: Array = []   # painted land to draw this frame: [texture, dst Rect2, src Rect2 or null]


## Painted-land mode (ui_hud greybox.terrain_shader.painted_land): the textures MapView wants drawn this frame, each as
## [texture, dst rect (local px), src rect in texture px or null for the whole texture]; the shader puts the game's
## water over them along the true coast.
func set_layers(layers: Array) -> void:
	_layers = layers
	queue_redraw()


func _draw() -> void:
	if not _ready_ok:
		return
	if not is_painted():
		draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
		return
	for l in _layers:
		if l[2] == null:
			draw_texture_rect(l[0], l[1], false)
		else:
			draw_texture_rect_region(l[0], l[1], l[2])


## Whether the land is the painted layer (true) or the shader's biome textures (false).
func is_painted() -> bool:
	return _ready_ok and material is ShaderMaterial and (material as ShaderMaterial).get_shader_parameter("painted_land") == true


## The alive layer's clock (AliveLayer): [param seconds] since the map opened, held still under reduced motion.
func set_alive_time(seconds: float) -> void:
	if _ready_ok:
		(material as ShaderMaterial).set_shader_parameter("alive_time", seconds)


## This season's offset to the mean temperature, in C (winter below 0): moves the seasonal snow line.
func set_snow_shift(celsius: float) -> void:
	if _ready_ok:
		(material as ShaderMaterial).set_shader_parameter("snow_shift_c", celsius)


## Whether the data and textures loaded.
func is_ready() -> bool:
	return _ready_ok


## Tells the shader where the map is: [param origin] the local px of tile (0, 0), [param px] screen px per tile, and
## [param grid] the map size in tiles.
func set_view(origin: Vector2, px: float, grid: Vector2) -> void:
	if not _ready_ok:
		return
	var mat := material as ShaderMaterial
	mat.set_shader_parameter("map_origin", origin)
	mat.set_shader_parameter("px_per_tile", px)
	mat.set_shader_parameter("grid", grid)


## Builds and caches a deterministic 3-channel seamless RGB noise texture with independent seeded channels (R/G/B)
## so shader 2D warps/shimmers avoid grayscale diagonal correlation.
static func _decorrelated_noise_texture() -> ImageTexture:
	if _noise_tex_cache != null:
		return _noise_tex_cache
	const SIZE := 256
	const SEEDS := [11, 37, 73]
	var channels: Array[PackedByteArray] = []
	for s in SEEDS:
		var fn := FastNoiseLite.new()
		fn.frequency = 0.024
		fn.seed = int(s)
		var ch_img: Image = fn.get_seamless_image(SIZE, SIZE)
		if ch_img.get_format() != Image.FORMAT_L8:
			ch_img.convert(Image.FORMAT_L8)
		channels.append(ch_img.get_data())
	var rgb := PackedByteArray()
	rgb.resize(SIZE * SIZE * 3)
	var cr: PackedByteArray = channels[0]
	var cg: PackedByteArray = channels[1]
	var cb: PackedByteArray = channels[2]
	for i in SIZE * SIZE:
		var o: int = i * 3
		rgb[o] = cr[i]
		rgb[o + 1] = cg[i]
		rgb[o + 2] = cb[i]
	var img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, rgb)
	_noise_tex_cache = ImageTexture.create_from_image(img)
	return _noise_tex_cache


static func _parse_meta(meta_path: String) -> Dictionary:
	if meta_path == "" or not FileAccess.file_exists(meta_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not (parsed is Dictionary):
		push_warning("TerrainView: invalid meta.json at '%s'" % meta_path)
		return {}
	var meta: Dictionary = parsed as Dictionary
	if int(meta.get("width", 0)) <= 0 or int(meta.get("height", 0)) <= 0:
		push_warning("TerrainView: invalid dimensions in meta.json at '%s'" % meta_path)
		return {}
	return meta


static func _bytes_per_pixel(fmt: int) -> int:
	match fmt:
		Image.FORMAT_L8, Image.FORMAT_R8:
			return 1
		Image.FORMAT_LA8, Image.FORMAT_RG8, Image.FORMAT_RH:
			return 2
		Image.FORMAT_RGB8:
			return 3
		Image.FORMAT_RGBA8, Image.FORMAT_RF, Image.FORMAT_RGH:
			return 4
		Image.FORMAT_RGBH:
			return 6
		Image.FORMAT_RGBAH, Image.FORMAT_RGF:
			return 8
		Image.FORMAT_RGBF:
			return 12
		Image.FORMAT_RGBAF:
			return 16
		_:
			return 0


static func _raw(path: String, w: int, h: int, fmt: int) -> ImageTexture:
	if w <= 0 or h <= 0 or path == "" or not FileAccess.file_exists(path):
		push_warning("TerrainView._raw: missing raw terrain file '%s'" % path)
		return null
	var bpp: int = _bytes_per_pixel(fmt)
	if bpp <= 0:
		push_warning("TerrainView._raw: unsupported format %d for '%s'" % [fmt, path])
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.size() >= 2 and bytes[0] == 0x1f and bytes[1] == 0x8b:
		bytes = bytes.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	var expected_bytes: int = w * h * bpp
	if bytes.is_empty() or bytes.size() != expected_bytes:
		push_warning("TerrainView._raw: byte size mismatch for '%s' (got %d, expected %d)" % [path, bytes.size(), expected_bytes])
		return null
	var img := Image.create_from_data(w, h, false, fmt, bytes)
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)
