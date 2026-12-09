class_name TerrainView
extends Control
## The map's near terrain drawn by a shader from the game's own data (canvas_map_terrain.gdshader; user 2026-11-23:
## "Paradox-style shader"): biome textures blended by the biome map, lit by the true elevation, the shore at the true
## coast, water coloured by depth, rivers from the river cells. MapView places it behind its own drawing and tells it
## where the map is each time the view changes. Display only.

const SHADER := preload("res://src/ui/map/canvas_map_terrain.gdshader")
const QI_DENSITY_MIN := 1.08
const QI_DENSITY_MAX := 1.98

static var _noise_tex_cache: ImageTexture = null
static var _dummy_1x1_cache: ImageTexture = null
static var _qi_maps_cache: Dictionary = {}

var _ready_ok: bool = false
var _qi_loaded: bool = false
var _qi_essence_enabled: bool = true
var _qi_strength_cfg: float = 1.0


## Loads the baked data in [param dir] (tools/asset-pipeline/map/terrain/bake_data.py) and the texture array; returns
## false (and draws nothing) when a file is missing or malformed.
func load_data(dir: String, knobs: Dictionary = {}) -> bool:
	_ready_ok = false
	_qi_loaded = false
	_qi_strength_cfg = 1.0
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
	var dummy_tex: ImageTexture = _dummy_1x1_texture()
	mat.set_shader_parameter("qi_color_map", dummy_tex)
	mat.set_shader_parameter("qi_flow_map", dummy_tex)
	for k in knobs:   # ui_hud.json greybox.terrain_shader: any shader uniform by name
		if not str(k).begins_with("_") and k not in ["enabled", "dir"]:
			var v: Variant = knobs[k]
			if str(k) == "qi_essence_strength":
				_qi_strength_cfg = clampf(float(v), 0.0, 2.0)
			if v is String and str(v).begins_with("#"):   # colours are written as #rrggbb in the config
				v = Color.from_string(str(v), Color.WHITE)
			elif v is Array and (v as Array).size() == 2:   # a vec2 uniform is written as [x, y]
				v = Vector2(float(v[0]), float(v[1]))
			mat.set_shader_parameter(str(k), v)
	mat.set_shader_parameter("qi_essence_strength", _qi_strength_cfg if _qi_essence_enabled else 0.0)
	material = mat
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	_ready_ok = true
	queue_redraw()
	return true


## Builds (or reuses from the per-process static cache) the continuous `qi_color_map` and `qi_flow_map` GPU textures
## from [param grid] (`ContinentGrid` with loaded qi layers) and binds them to this view's terrain shader material.
## Returns false cleanly when [param grid] lacks qi layers or the terrain shader is not ready.
func load_qi_maps(grid: ContinentGrid) -> bool:
	_qi_loaded = false
	if not _ready_ok or not (material is ShaderMaterial):
		return false
	var maps: Dictionary = build_qi_textures(grid)
	if maps.is_empty():
		return false
	var mat := material as ShaderMaterial
	mat.set_shader_parameter("qi_color_map", maps["color"])
	mat.set_shader_parameter("qi_flow_map", maps["flow"])
	mat.set_shader_parameter("qi_essence_strength", _qi_strength_cfg if _qi_essence_enabled else 0.0)
	_qi_loaded = true
	queue_redraw()
	return true


## Enables or disables the terrain-integrated GPU Linh Khí flow pass (defaults to true).
func set_qi_essence_enabled(enabled: bool) -> void:
	_qi_essence_enabled = enabled
	if _ready_ok and material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter(
			"qi_essence_strength",
			_qi_strength_cfg if _qi_essence_enabled else 0.0
		)
	queue_redraw()


## Returns true when the terrain-integrated GPU Linh Khí flow pass is enabled.
func is_qi_essence_enabled() -> bool:
	return _qi_essence_enabled


## Returns true when continuous `qi_color_map` and `qi_flow_map` textures have been bound to the terrain shader.
func has_qi_maps() -> bool:
	return _qi_loaded


## Builds (or reuses from static cache) the multi-pass smoothed continent qi-density field
## (`{width: int, height: int, density_field: PackedFloat32Array}`) from [param grid], or `{}` when qi is absent.
static func build_qi_density_field(grid: ContinentGrid) -> Dictionary:
	var maps: Dictionary = build_qi_textures(grid)
	if maps.is_empty() or not maps.has("density_field"):
		return {}
	return {
		"width": int(maps["width"]),
		"height": int(maps["height"]),
		"density_field": maps["density_field"] as PackedFloat32Array,
	}


## Builds and statically caches continuous `width x height` linear-filtered `qi_color_map` and `qi_flow_map`
## `ImageTexture`s plus a multi-pass smoothed `density_field` (`PackedFloat32Array`) from [param grid]
## (`{color, flow, density_field, width, height}`, or `{}` when qi is absent).
static func build_qi_textures(grid: ContinentGrid) -> Dictionary:
	if grid == null or not grid.has_qi() or grid.width <= 0 or grid.height <= 0:
		return {}
	var w: int = grid.width
	var h: int = grid.height
	var n: int = w * h
	var den1_info: Dictionary = grid.layer_info("DEN1")
	var den1_bytes: PackedByteArray = den1_info.get("data", PackedByteArray())
	if den1_bytes.size() < n * 2:
		return {}
	var mid_o: int = (n / 2) * 2
	var cache_key: String = "%dx%d|%d|%d|%d" % [
		w, h,
		den1_bytes.decode_u16(0),
		den1_bytes.decode_u16(mid_o),
		den1_bytes.decode_u16((n - 1) * 2),
	]
	if _qi_maps_cache.has(cache_key):
		return _qi_maps_cache[cache_key] as Dictionary

	var bio1: PackedByteArray = grid.layer_info("BIO1").get("data", PackedByteArray())
	var bio2: PackedByteArray = grid.layer_info("BIO2").get("data", PackedByteArray())
	var bio3: PackedByteArray = grid.layer_info("BIO3").get("data", PackedByteArray())
	var shr1: PackedByteArray = grid.layer_info("SHR1").get("data", PackedByteArray())
	var shr2: PackedByteArray = grid.layer_info("SHR2").get("data", PackedByteArray())
	var shr3: PackedByteArray = grid.layer_info("SHR3").get("data", PackedByteArray())
	var den2_bytes: PackedByteArray = grid.layer_info("DEN2").get("data", PackedByteArray())
	var den3_bytes: PackedByteArray = grid.layer_info("DEN3").get("data", PackedByteArray())
	if bio1.size() < n or shr1.size() < n:
		return {}

	var s_mo: Array[PackedByteArray] = [
		grid.layer_info("S1MO").get("data", PackedByteArray()),
		grid.layer_info("S2MO").get("data", PackedByteArray()),
		grid.layer_info("S3MO").get("data", PackedByteArray()),
	]
	var s_ho: Array[PackedByteArray] = [
		grid.layer_info("S1HO").get("data", PackedByteArray()),
		grid.layer_info("S2HO").get("data", PackedByteArray()),
		grid.layer_info("S3HO").get("data", PackedByteArray()),
	]
	var s_th: Array[PackedByteArray] = [
		grid.layer_info("S1TH").get("data", PackedByteArray()),
		grid.layer_info("S2TH").get("data", PackedByteArray()),
		grid.layer_info("S3TH").get("data", PackedByteArray()),
	]
	var s_ki: Array[PackedByteArray] = [
		grid.layer_info("S1KI").get("data", PackedByteArray()),
		grid.layer_info("S2KI").get("data", PackedByteArray()),
		grid.layer_info("S3KI").get("data", PackedByteArray()),
	]
	var s_ty: Array[PackedByteArray] = [
		grid.layer_info("S1TY").get("data", PackedByteArray()),
		grid.layer_info("S2TY").get("data", PackedByteArray()),
		grid.layer_info("S3TY").get("data", PackedByteArray()),
	]
	var v_qu: Array[PackedByteArray] = [
		grid.layer_info("V1QU").get("data", PackedByteArray()),
		grid.layer_info("V2QU").get("data", PackedByteArray()),
		grid.layer_info("V3QU").get("data", PackedByteArray()),
	]
	var v_lo: Array[PackedByteArray] = [
		grid.layer_info("V1LO").get("data", PackedByteArray()),
		grid.layer_info("V2LO").get("data", PackedByteArray()),
		grid.layer_info("V3LO").get("data", PackedByteArray()),
	]
	var v_ba: Array[PackedByteArray] = [
		grid.layer_info("V1BA").get("data", PackedByteArray()),
		grid.layer_info("V2BA").get("data", PackedByteArray()),
		grid.layer_info("V3BA").get("data", PackedByteArray()),
	]
	var v_am: Array[PackedByteArray] = [
		grid.layer_info("V1AM").get("data", PackedByteArray()),
		grid.layer_info("V2AM").get("data", PackedByteArray()),
		grid.layer_info("V3AM").get("data", PackedByteArray()),
	]
	var v_ph: Array[PackedByteArray] = [
		grid.layer_info("V1PH").get("data", PackedByteArray()),
		grid.layer_info("V2PH").get("data", PackedByteArray()),
		grid.layer_info("V3PH").get("data", PackedByteArray()),
	]

	var raw_a := PackedFloat32Array()
	raw_a.resize(n)
	var raw_den := PackedFloat32Array()
	raw_den.resize(n)
	var raw_r := PackedFloat32Array()
	raw_r.resize(n)
	var raw_g := PackedFloat32Array()
	raw_g.resize(n)
	var raw_b := PackedFloat32Array()
	raw_b.resize(n)
	var raw_fr := PackedFloat32Array()
	raw_fr.resize(n)
	var raw_fg := PackedFloat32Array()
	raw_fg.resize(n)
	var raw_fb := PackedFloat32Array()
	raw_fb.resize(n)
	var raw_fa := PackedFloat32Array()
	raw_fa.resize(n)
	var sea_mask := PackedByteArray()
	sea_mask.resize(n)
	var blur_mask := PackedByteArray()
	blur_mask.resize(n)
	var has_part2: bool = bio2.size() >= n and shr2.size() >= n and den2_bytes.size() >= n * 2
	var has_part3: bool = bio3.size() >= n and shr3.size() >= n and den3_bytes.size() >= n * 2

	for i in n:
		var b1: int = bio1[i]
		var s1: int = shr1[i]
		if b1 == 18 and s1 >= 100:
			sea_mask[i] = 1
			continue
		var w1: int = s1 if (b1 != 17 and b1 != 18) else 0
		var w2: int = 0
		var w3: int = 0
		if s1 < 100:
			if has_part2:
				var b2: int = bio2[i]
				if b2 != 17 and b2 != 18:
					w2 = shr2[i]
			if has_part3:
				var b3: int = bio3[i]
				if b3 != 17 and b3 != 18:
					w3 = shr3[i]
		var tot_w: int = w1 + w2 + w3
		if tot_w <= 0:
			if b1 == 18:
				sea_mask[i] = 1
			continue
		var i2: int = i * 2
		var den_num: float = 0.0
		if w1 > 0:
			den_num += float(den1_bytes.decode_u16(i2)) * float(w1)
		if w2 > 0:
			den_num += float(den2_bytes.decode_u16(i2)) * float(w2)
		if w3 > 0:
			den_num += float(den3_bytes.decode_u16(i2)) * float(w3)
		var density: float = den_num / (float(tot_w) * 1000.0)
		raw_den[i] = density
		if density <= QI_DENSITY_MIN:
			continue

		var edge: float = clampf((density - QI_DENSITY_MIN) / 0.14, 0.0, 1.0)
		var edge_s: float = edge * edge * (3.0 - 2.0 * edge)
		var body: float = clampf((density - 1.12) / (QI_DENSITY_MAX - 1.12), 0.0, 1.0)
		var strength: float = edge_s * lerpf(0.42, 1.0, pow(body, 0.72))
		raw_a[i] = strength
		blur_mask[i] = 1

		var inv_w: float = 1.0 / (float(tot_w) * 10000.0)
		var mo: float = 0.0
		var ho: float = 0.0
		var th: float = 0.0
		var ki: float = 0.0
		var ty: float = 0.0
		var qu: float = 0.0
		var lo: float = 0.0
		var ba: float = 0.0
		var am: float = 0.0
		var ph: float = 0.0
		if w1 > 0:
			var fw1: float = float(w1)
			mo += float(s_mo[0].decode_u16(i2)) * fw1
			ho += float(s_ho[0].decode_u16(i2)) * fw1
			th += float(s_th[0].decode_u16(i2)) * fw1
			ki += float(s_ki[0].decode_u16(i2)) * fw1
			ty += float(s_ty[0].decode_u16(i2)) * fw1
			qu += float(v_qu[0].decode_u16(i2)) * fw1
			lo += float(v_lo[0].decode_u16(i2)) * fw1
			ba += float(v_ba[0].decode_u16(i2)) * fw1
			am += float(v_am[0].decode_u16(i2)) * fw1
			ph += float(v_ph[0].decode_u16(i2)) * fw1
		if w2 > 0:
			var fw2: float = float(w2)
			mo += float(s_mo[1].decode_u16(i2)) * fw2
			ho += float(s_ho[1].decode_u16(i2)) * fw2
			th += float(s_th[1].decode_u16(i2)) * fw2
			ki += float(s_ki[1].decode_u16(i2)) * fw2
			ty += float(s_ty[1].decode_u16(i2)) * fw2
			qu += float(v_qu[1].decode_u16(i2)) * fw2
			lo += float(v_lo[1].decode_u16(i2)) * fw2
			ba += float(v_ba[1].decode_u16(i2)) * fw2
			am += float(v_am[1].decode_u16(i2)) * fw2
			ph += float(v_ph[1].decode_u16(i2)) * fw2
		if w3 > 0:
			var fw3: float = float(w3)
			mo += float(s_mo[2].decode_u16(i2)) * fw3
			ho += float(s_ho[2].decode_u16(i2)) * fw3
			th += float(s_th[2].decode_u16(i2)) * fw3
			ki += float(s_ki[2].decode_u16(i2)) * fw3
			ty += float(s_ty[2].decode_u16(i2)) * fw3
			qu += float(v_qu[2].decode_u16(i2)) * fw3
			lo += float(v_lo[2].decode_u16(i2)) * fw3
			ba += float(v_ba[2].decode_u16(i2)) * fw3
			am += float(v_am[2].decode_u16(i2)) * fw3
			ph += float(v_ph[2].decode_u16(i2)) * fw3

		mo *= inv_w
		ho *= inv_w
		th *= inv_w
		ki *= inv_w
		ty *= inv_w
		qu *= inv_w
		lo *= inv_w
		ba *= inv_w
		am *= inv_w
		ph *= inv_w

		# Power-weighted core blend (p = 2.5) keeps biome identities vivid while preserving silky border gradients.
		var c_mo: float = mo * mo * sqrt(maxf(mo, 0.0))
		var c_ho: float = ho * ho * sqrt(maxf(ho, 0.0))
		var c_th: float = th * th * sqrt(maxf(th, 0.0))
		var c_ki: float = ki * ki * sqrt(maxf(ki, 0.0))
		var c_ty: float = ty * ty * sqrt(maxf(ty, 0.0))
		var c_sum: float = maxf(c_mo + c_ho + c_th + c_ki + c_ty, 1e-6)
		c_mo /= c_sum
		c_ho /= c_sum
		c_th /= c_sum
		c_ki /= c_sum
		c_ty /= c_sum

		# Core RGB palette:
		# moc #4CF29E, hoa #FF7E2E, tho #F5C44E, kim #D6E6FF (sword-silver & celestial champagne), thuy #4CE2FF
		var cr: float = c_mo * 0.298 + c_ho * 1.000 + c_th * 0.961 + c_ki * 0.839 + c_ty * 0.298
		var cg: float = c_mo * 0.949 + c_ho * 0.494 + c_th * 0.769 + c_ki * 0.902 + c_ty * 0.886
		var cb: float = c_mo * 0.620 + c_ho * 0.180 + c_th * 0.306 + c_ki * 1.000 + c_ty * 1.000

		# Core flow parameters: R = valley/mist affinity, G = peak/ridge affinity, B = flow tempo, A = crispness
		var fr: float = c_mo * 0.85 + c_ho * 0.00 + c_th * 0.00 + c_ki * 0.00 + c_ty * 0.95
		var fg: float = c_mo * 0.20 + c_ho * 0.92 + c_th * 0.55 + c_ki * 0.88 + c_ty * 0.12
		var fb: float = c_mo * 0.50 + c_ho * 0.90 + c_th * 0.50 + c_ki * 0.88 + c_ty * 0.15
		var fa: float = c_mo * 0.35 + c_ho * 0.84 + c_th * 0.46 + c_ki * 0.88 + c_ty * 0.28

		# Rare variants (quang #FFE97D, loi #9D7EFF, bang #8AE4FF, am #AF7EFF, phong #7CF5DC):
		# Blend strongly toward rare variant palette when share is significant (>= 0.08).
		var v_max: float = maxf(qu, maxf(lo, maxf(ba, maxf(am, ph))))
		if v_max > 0.04:
			var v_qu_w: float = qu * qu
			var v_lo_w: float = lo * lo
			var v_ba_w: float = ba * ba
			var v_am_w: float = am * am
			var v_ph_w: float = ph * ph
			var v_sum: float = maxf(v_qu_w + v_lo_w + v_ba_w + v_am_w + v_ph_w, 1e-6)
			v_qu_w /= v_sum
			v_lo_w /= v_sum
			v_ba_w /= v_sum
			v_am_w /= v_sum
			v_ph_w /= v_sum

			var vr: float = v_qu_w * 1.000 + v_lo_w * 0.616 + v_ba_w * 0.541 + v_am_w * 0.686 + v_ph_w * 0.486
			var vg: float = v_qu_w * 0.914 + v_lo_w * 0.494 + v_ba_w * 0.894 + v_am_w * 0.494 + v_ph_w * 0.961
			var vb: float = v_qu_w * 0.490 + v_lo_w * 1.000 + v_ba_w * 1.000 + v_am_w * 1.000 + v_ph_w * 0.863

			var vfr: float = v_qu_w * 0.00 + v_lo_w * 0.00 + v_ba_w * 0.72 + v_am_w * 0.88 + v_ph_w * 0.76
			var vfg: float = v_qu_w * 0.95 + v_lo_w * 0.95 + v_ba_w * 0.80 + v_am_w * 0.18 + v_ph_w * 0.78
			var vfb: float = v_qu_w * 0.90 + v_lo_w * 0.92 + v_ba_w * 0.16 + v_am_w * 0.48 + v_ph_w * 0.16
			var vfa: float = v_qu_w * 0.86 + v_lo_w * 0.95 + v_ba_w * 0.68 + v_am_w * 0.32 + v_ph_w * 0.54

			var tv: float = clampf((v_max - 0.04) / 0.12, 0.0, 1.0)
			var vw: float = tv * tv * (3.0 - 2.0 * tv) * 0.92
			cr = lerpf(cr, vr, vw)
			cg = lerpf(cg, vg, vw)
			cb = lerpf(cb, vb, vw)
			fr = lerpf(fr, vfr, vw)
			fg = lerpf(fg, vfg, vw)
			fb = lerpf(fb, vfb, vw)
			fa = lerpf(fa, vfa, vw)

		# Pre-multiply by strength so the 3x3 Gaussian blur runs with zero per-neighbor alpha multiplications.
		raw_r[i] = cr * strength
		raw_g[i] = cg * strength
		raw_b[i] = cb * strength
		raw_fr[i] = fr * strength
		raw_fg[i] = fg * strength
		raw_fb[i] = fb * strength
		raw_fa[i] = fa * strength

	# Dilate blur_mask by 1 tile around active cells so Pass 2 skips ~85% of the grid immediately.
	var eval_mask := PackedByteArray()
	eval_mask.resize(n)
	for y in h:
		var r_0: int = y * w
		var ym1: int = maxi(0, y - 1) * w
		var yp1: int = mini(h - 1, y + 1) * w
		for x in w:
			if blur_mask[r_0 + x] == 0:
				continue
			var xm1: int = maxi(0, x - 1)
			var xp1: int = mini(w - 1, x + 1)
			eval_mask[ym1 + xm1] = 1
			eval_mask[ym1 + x] = 1
			eval_mask[ym1 + xp1] = 1
			eval_mask[r_0 + xm1] = 1
			eval_mask[r_0 + x] = 1
			eval_mask[r_0 + xp1] = 1
			eval_mask[yp1 + xm1] = 1
			eval_mask[yp1 + x] = 1
			eval_mask[yp1 + xp1] = 1

	# 1-pass 3x3 Gaussian smoothing on A and alpha-weighted RGB/flow (zero blocky tile edges, zero dark boundary bleed).
	var col_bytes := PackedByteArray()
	col_bytes.resize(n * 4)
	var flow_bytes := PackedByteArray()
	flow_bytes.resize(n * 4)

	for y in h:
		var ym1: int = maxi(0, y - 1) * w
		var r_0: int = y * w
		var yp1: int = mini(h - 1, y + 1) * w
		for x in w:
			var idx: int = r_0 + x
			if eval_mask[idx] == 0 or sea_mask[idx] != 0:
				continue
			var xm1: int = maxi(0, x - 1)
			var xp1: int = mini(w - 1, x + 1)
			var i00: int = ym1 + xm1
			var i10: int = ym1 + x
			var i20: int = ym1 + xp1
			var i01: int = r_0 + xm1
			var i21: int = r_0 + xp1
			var i02: int = yp1 + xm1
			var i12: int = yp1 + x
			var i22: int = yp1 + xp1

			var wa_sum: float = (
				raw_a[i00] + raw_a[i20] + raw_a[i02] + raw_a[i22]
				+ (raw_a[i10] + raw_a[i01] + raw_a[i21] + raw_a[i12]) * 2.0
				+ raw_a[idx] * 4.0
			)
			if wa_sum <= 0.0005:
				continue

			var a_out: float = clampf(wa_sum * 0.0625, 0.0, 1.0)
			var inv_wa: float = 255.0 / wa_sum

			var out_r: float = (raw_r[i00] + raw_r[i20] + raw_r[i02] + raw_r[i22] + (raw_r[i10] + raw_r[i01] + raw_r[i21] + raw_r[i12]) * 2.0 + raw_r[idx] * 4.0) * inv_wa
			var out_g: float = (raw_g[i00] + raw_g[i20] + raw_g[i02] + raw_g[i22] + (raw_g[i10] + raw_g[i01] + raw_g[i21] + raw_g[i12]) * 2.0 + raw_g[idx] * 4.0) * inv_wa
			var out_b: float = (raw_b[i00] + raw_b[i20] + raw_b[i02] + raw_b[i22] + (raw_b[i10] + raw_b[i01] + raw_b[i21] + raw_b[i12]) * 2.0 + raw_b[idx] * 4.0) * inv_wa

			var out_fr: float = (raw_fr[i00] + raw_fr[i20] + raw_fr[i02] + raw_fr[i22] + (raw_fr[i10] + raw_fr[i01] + raw_fr[i21] + raw_fr[i12]) * 2.0 + raw_fr[idx] * 4.0) * inv_wa
			var out_fg: float = (raw_fg[i00] + raw_fg[i20] + raw_fg[i02] + raw_fg[i22] + (raw_fg[i10] + raw_fg[i01] + raw_fg[i21] + raw_fg[i12]) * 2.0 + raw_fg[idx] * 4.0) * inv_wa
			var out_fb: float = (raw_fb[i00] + raw_fb[i20] + raw_fb[i02] + raw_fb[i22] + (raw_fb[i10] + raw_fb[i01] + raw_fb[i21] + raw_fb[i12]) * 2.0 + raw_fb[idx] * 4.0) * inv_wa
			var out_fa: float = (raw_fa[i00] + raw_fa[i20] + raw_fa[i02] + raw_fa[i22] + (raw_fa[i10] + raw_fa[i01] + raw_fa[i21] + raw_fa[i12]) * 2.0 + raw_fa[idx] * 4.0) * inv_wa

			var o: int = idx * 4
			col_bytes[o] = clampi(int(round(out_r)), 0, 255)
			col_bytes[o + 1] = clampi(int(round(out_g)), 0, 255)
			col_bytes[o + 2] = clampi(int(round(out_b)), 0, 255)
			col_bytes[o + 3] = clampi(int(round(a_out * 255.0)), 0, 255)
			flow_bytes[o] = clampi(int(round(out_fr)), 0, 255)
			flow_bytes[o + 1] = clampi(int(round(out_fg)), 0, 255)
			flow_bytes[o + 2] = clampi(int(round(out_fb)), 0, 255)
			flow_bytes[o + 3] = clampi(int(round(out_fa)), 0, 255)

	var smooth_den: PackedFloat32Array = _smooth_qi_density_field(raw_den, w, h, 3)
	var col_img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, col_bytes)
	var flow_img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, flow_bytes)
	var out := {
		"color": ImageTexture.create_from_image(col_img),
		"flow": ImageTexture.create_from_image(flow_img),
		"density_field": smooth_den,
		"width": w,
		"height": h,
	}
	_qi_maps_cache[cache_key] = out
	return out


## Multi-pass separable radius-2 box smoothing (3 passes ~= Gaussian sigma 2.45 tiles, ~4-5 tile smooth span) so
## continent qi gradients flow smoothly uphill from lower-qi plains/foothills into higher-qi Spirit Lands & Dragon Veins
## with zero single-tile jitter.
static func _smooth_qi_density_field(src: PackedFloat32Array, w: int, h: int, passes: int = 3) -> PackedFloat32Array:
	var n: int = w * h
	if n <= 0 or src.size() != n or passes <= 0:
		return src.duplicate()
	var cur: PackedFloat32Array = src.duplicate()
	var tmp := PackedFloat32Array()
	tmp.resize(n)
	var dst := PackedFloat32Array()
	dst.resize(n)
	for _p in passes:
		# Horizontal radius-2 pass (`cur` -> `tmp`)
		if w >= 5:
			for y in h:
				var ro: int = y * w
				var acc: float = cur[ro] * 3.0 + cur[ro + 1] + cur[ro + 2]
				tmp[ro] = acc * 0.2
				for x in range(1, w):
					var add_x: int = mini(x + 2, w - 1)
					var sub_x: int = maxi(x - 3, 0)
					acc += cur[ro + add_x] - cur[ro + sub_x]
					tmp[ro + x] = acc * 0.2
		else:
			for y in h:
				var ro: int = y * w
				for x in w:
					var acc: float = 0.0
					for dx in range(-2, 3):
						acc += cur[ro + clampi(x + dx, 0, w - 1)]
					tmp[ro + x] = acc * 0.2
		# Vertical radius-2 pass (`tmp` -> `dst`)
		if h >= 5:
			for x in w:
				var acc: float = tmp[x] * 3.0 + tmp[w + x] + tmp[2 * w + x]
				dst[x] = acc * 0.2
				for y in range(1, h):
					var add_y: int = mini(y + 2, h - 1)
					var sub_y: int = maxi(y - 3, 0)
					acc += tmp[add_y * w + x] - tmp[sub_y * w + x]
					dst[y * w + x] = acc * 0.2
		else:
			for x in w:
				for y in h:
					var acc: float = 0.0
					for dy in range(-2, 3):
						acc += tmp[clampi(y + dy, 0, h - 1) * w + x]
					dst[y * w + x] = acc * 0.2
		var swap: PackedFloat32Array = cur
		cur = dst
		dst = swap
	return cur


static func _dummy_1x1_texture() -> ImageTexture:
	if _dummy_1x1_cache != null:
		return _dummy_1x1_cache
	var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	_dummy_1x1_cache = ImageTexture.create_from_image(img)
	return _dummy_1x1_cache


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
